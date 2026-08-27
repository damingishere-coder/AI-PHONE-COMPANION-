import Foundation

public enum RelationshipProposalStance: Equatable, Sendable {
    case accepted
    case rejected
    case deferred
}

public enum RelationshipEvolutionOutcome: Equatable, Sendable {
    case noCandidate
    case alreadyProcessed
    case eventRecorded(type: String)
    case relationshipChanged(from: String, to: String)
}

public struct RelationshipEvolutionCandidate: Equatable, Sendable {
    public let type: String
    public let targetState: String?
    public let stance: RelationshipProposalStance
    public let summary: String
    public let isGradualAffection: Bool
}

public struct RelationshipCandidateRecognizer: Sendable {
    public init() {}

    public func recognize(
        userUtterances: [String],
        companionUtterances: [String]
    ) -> RelationshipEvolutionCandidate? {
        let user = normalized(userUtterances)
        let companion = normalized(companionUtterances)
        guard !user.isEmpty, !companion.isEmpty else { return nil }

        if containsAny(user, ["分手", "别再联系", "到此为止", "我们结束吧"]),
           let stance = stance(in: companion, accepting: ["我尊重你的决定", "那就这样", "我接受", "好，那我们"]) {
            return RelationshipEvolutionCandidate(
                type: eventType(prefix: "separation", stance: stance),
                targetState: stance == .accepted ? "已经分开" : nil,
                stance: stance,
                summary: summary(for: "分开提议", stance: stance),
                isGradualAffection: false
            )
        }

        if containsAny(user, ["还是做朋友", "做朋友吧", "回到朋友"]),
           let stance = stance(
               in: companion,
               accepting: ["好，那就做朋友", "好，就做朋友", "可以", "我愿意", "做朋友"]
           ) {
            return RelationshipEvolutionCandidate(
                type: eventType(prefix: "friendship", stance: stance),
                targetState: stance == .accepted ? "朋友" : nil,
                stance: stance,
                summary: summary(for: "朋友关系提议", stance: stance),
                isGradualAffection: false
            )
        }

        if containsAny(user, ["要不要在一起", "我们在一起", "做我男朋友", "做我女朋友", "和我谈恋爱"]),
           let stance = stance(in: companion, accepting: ["好啊", "我愿意", "那我们就在一起", "可以试试", "我也想"]) {
            return RelationshipEvolutionCandidate(
                type: eventType(prefix: "romance", stance: stance),
                targetState: stance == .accepted ? "恋人" : nil,
                stance: stance,
                summary: summary(for: "恋爱关系提议", stance: stance),
                isGradualAffection: false
            )
        }

        let userAffection = containsAny(user, [
            "我喜欢你", "挺喜欢你的", "对你有感觉", "你对我很重要", "你对我真的很重要"
        ])
        let reciprocal = containsAny(companion, ["我也喜欢你", "我也越来越喜欢你", "你对我也很重要", "我对你也有感觉"])
        if userAffection, reciprocal {
            return RelationshipEvolutionCandidate(
                type: "mutualAffectionSignal",
                targetState: nil,
                stance: .accepted,
                summary: "双方表达了相互在意，但没有强制确认新的关系标签。",
                isGradualAffection: true
            )
        }
        return nil
    }

    private func stance(
        in companion: String,
        accepting acceptancePhrases: [String]
    ) -> RelationshipProposalStance? {
        if containsAny(companion, ["再给我一点时间", "再看看", "想一想", "慢一点", "还没准备好"]) {
            return .deferred
        }
        if containsAny(companion, [
            "不想", "不能答应", "还是做朋友", "没办法答应", "不愿意",
            "不好", "不太好", "不可以", "不要", "不合适", "不适合", "不行", "算了"
        ]) {
            return .rejected
        }
        if containsAny(companion, acceptancePhrases) { return .accepted }
        return nil
    }

    private func eventType(prefix: String, stance: RelationshipProposalStance) -> String {
        switch stance {
        case .accepted: "\(prefix)Accepted"
        case .rejected: "\(prefix)Rejected"
        case .deferred: "\(prefix)Deferred"
        }
    }

    private func summary(for proposal: String, stance: RelationshipProposalStance) -> String {
        switch stance {
        case .accepted: "双方自然确认了\(proposal)。"
        case .rejected: "用户提出\(proposal)，TA 保持边界并拒绝，当前关系不变。"
        case .deferred: "用户提出\(proposal)，TA 希望慢一点，当前关系不变。"
        }
    }

    private func normalized(_ utterances: [String]) -> String {
        utterances.joined(separator: " ")
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\n", with: "")
    }

    private func containsAny(_ text: String, _ phrases: [String]) -> Bool {
        phrases.contains { text.contains($0) }
    }
}

@MainActor
public final class RelationshipEvolutionService {
    private let repository: any RelationshipEventRepository
    private let recognizer: RelationshipCandidateRecognizer

    public init(
        repository: any RelationshipEventRepository,
        recognizer: RelationshipCandidateRecognizer = RelationshipCandidateRecognizer()
    ) {
        self.repository = repository
        self.recognizer = recognizer
    }

    public func process(
        companion: CompanionTA,
        callId: UUID,
        userUtterances: [String],
        companionUtterances: [String],
        at date: Date = .now
    ) throws -> RelationshipEvolutionOutcome {
        let history = try repository.fetchHistory(for: companion.id)
        guard !history.contains(where: { $0.sourceCallId == callId }) else {
            return .alreadyProcessed
        }
        guard let candidate = recognizer.recognize(
            userUtterances: userUtterances,
            companionUtterances: companionUtterances
        ) else { return .noCandidate }

        if candidate.isGradualAffection {
            let priorCalls = Set(history.compactMap { event -> UUID? in
                guard event.type == "mutualAffectionSignal" else { return nil }
                return event.sourceCallId
            })
            if priorCalls.count >= 2, Self.isFriendLike(companion.relationshipState) {
                return try applyChange(
                    companion: companion,
                    callId: callId,
                    type: "naturalEvolution",
                    targetState: "暧昧",
                    summary: "多次不同通话中的双向在意自然累积，关系进入暧昧阶段。",
                    date: date
                )
            }
        }

        if candidate.stance == .accepted, let target = candidate.targetState,
           target != companion.relationshipState {
            return try applyChange(
                companion: companion,
                callId: callId,
                type: candidate.type,
                targetState: target,
                summary: candidate.summary,
                date: date
            )
        }

        let event = RelationshipEvent(
            taId: companion.id,
            type: candidate.type,
            fromState: companion.relationshipState,
            toState: companion.relationshipState,
            summary: candidate.summary,
            sourceCallId: callId,
            createdAt: date
        )
        try repository.save(event)
        return .eventRecorded(type: candidate.type)
    }

    private func applyChange(
        companion: CompanionTA,
        callId: UUID,
        type: String,
        targetState: String,
        summary: String,
        date: Date
    ) throws -> RelationshipEvolutionOutcome {
        let original = companion.relationshipState
        let event = RelationshipEvent(
            taId: companion.id,
            type: type,
            fromState: original,
            toState: targetState,
            summary: summary,
            sourceCallId: callId,
            createdAt: date
        )
        companion.relationshipState = targetState
        do {
            try repository.saveEvolution(event, updating: companion)
            return .relationshipChanged(from: original, to: targetState)
        } catch {
            companion.relationshipState = original
            throw error
        }
    }

    private static func isFriendLike(_ state: String) -> Bool {
        state.contains("朋友") && !state.contains("恋人")
    }
}
