import Foundation

public struct CallBehaviorConfiguration: Equatable, Sendable {
    public let ringCountRange: ClosedRange<Int>
    public let silenceNudgeAfter: TimeInterval
    public let silenceGoodbyeAfter: TimeInterval
    public let goodbyeGracePeriod: TimeInterval
    public let maximumCallDuration: TimeInterval

    public init(
        ringCountRange: ClosedRange<Int> = 1 ... 3,
        silenceNudgeAfter: TimeInterval = 10,
        silenceGoodbyeAfter: TimeInterval = 180,
        goodbyeGracePeriod: TimeInterval = 3,
        maximumCallDuration: TimeInterval = 3_600
    ) {
        precondition(!ringCountRange.isEmpty)
        precondition(ringCountRange.lowerBound > 0)
        precondition(silenceNudgeAfter > 0)
        precondition(silenceGoodbyeAfter > silenceNudgeAfter)
        precondition(goodbyeGracePeriod >= 0)
        precondition(maximumCallDuration > silenceGoodbyeAfter)
        self.ringCountRange = ringCountRange
        self.silenceNudgeAfter = silenceNudgeAfter
        self.silenceGoodbyeAfter = silenceGoodbyeAfter
        self.goodbyeGracePeriod = goodbyeGracePeriod
        self.maximumCallDuration = maximumCallDuration
    }

    public static let v1 = CallBehaviorConfiguration()
}

public enum CallBehaviorAction: Equatable, Sendable {
    case requestContextualNudge
    case requestNaturalGoodbye
    case endAfterSilence
    case requestMaximumDurationGoodbye
    case endAtMaximumDuration
}

public enum RingCountPicker {
    public static func pick(
        source: UInt64,
        in range: ClosedRange<Int> = 1 ... 3
    ) -> Int {
        precondition(!range.isEmpty)
        let count = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(source % count)
    }

    public static func random(in range: ClosedRange<Int> = 1 ... 3) -> Int {
        pick(source: UInt64.random(in: .min ... .max), in: range)
    }
}

/// Provider-independent phone behavior. It deliberately controls timing in the
/// app layer so swapping the realtime model cannot change V1's phone semantics.
public struct CallBehaviorEngine: Sendable {
    public let configuration: CallBehaviorConfiguration

    private var lastParticipantActivityAt: Date?
    private var connectedAt: Date?
    private var contextualNudgeSent = false
    private var pendingEnd: PendingEnd?
    private var ended = false

    private enum PendingEnd: Sendable {
        case silence(Date)
        case maximumDuration(Date)

        var requestedAt: Date {
            switch self {
            case let .silence(date), let .maximumDuration(date): date
            }
        }
    }

    public init(configuration: CallBehaviorConfiguration = .v1) {
        self.configuration = configuration
    }

    public mutating func connected(at date: Date = .now) {
        connectedAt = date
        lastParticipantActivityAt = date
        contextualNudgeSent = false
        pendingEnd = nil
        ended = false
    }

    /// A user utterance begins a new conversational turn and permits one future
    /// silence nudge. If the user interrupts a pending goodbye, the call continues.
    public mutating func recordUserActivity(at date: Date = .now) {
        guard lastParticipantActivityAt != nil, !ended else { return }
        lastParticipantActivityAt = date
        contextualNudgeSent = false
        if case .silence = pendingEnd { pendingEnd = nil }
    }

    /// Companion audio keeps the silence clock honest but does not allow repeated
    /// nudges until the user speaks again.
    public mutating func recordCompanionActivity(at date: Date = .now) {
        guard lastParticipantActivityAt != nil, !ended else { return }
        lastParticipantActivityAt = date
    }

    /// Network recovery is not a meaningful exchange, but users should still get
    /// a full quiet interval after the connection returns.
    public mutating func recordConnectionRecovered(at date: Date = .now) {
        guard lastParticipantActivityAt != nil, !ended else { return }
        lastParticipantActivityAt = date
    }

    public mutating func actions(at date: Date = .now) -> [CallBehaviorAction] {
        guard !ended, let lastParticipantActivityAt else { return [] }

        if let pendingEnd {
            guard date.timeIntervalSince(pendingEnd.requestedAt)
                    >= configuration.goodbyeGracePeriod else { return [] }
            ended = true
            switch pendingEnd {
            case .silence: return [.endAfterSilence]
            case .maximumDuration: return [.endAtMaximumDuration]
            }
        }

        if let connectedAt,
           date.timeIntervalSince(connectedAt) >= configuration.maximumCallDuration {
            pendingEnd = .maximumDuration(date)
            return [.requestMaximumDurationGoodbye]
        }

        let silentFor = max(0, date.timeIntervalSince(lastParticipantActivityAt))
        if silentFor >= configuration.silenceGoodbyeAfter {
            pendingEnd = .silence(date)
            return [.requestNaturalGoodbye]
        }
        if silentFor >= configuration.silenceNudgeAfter, !contextualNudgeSent {
            contextualNudgeSent = true
            return [.requestContextualNudge]
        }
        return []
    }
}
