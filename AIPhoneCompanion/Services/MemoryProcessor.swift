import Foundation

public struct ExtractedMemory: Equatable, Sendable {
    public let type: MemoryType
    public let content: String
    public let importance: Double

    public init(type: MemoryType, content: String, importance: Double) {
        self.type = type
        self.content = content
        self.importance = min(max(importance, 0), 1)
    }
}

public struct ExtractedFutureEvent: Equatable, Sendable {
    public let title: String
    public let details: String
    public let expectedAt: Date?

    public init(title: String, details: String, expectedAt: Date?) {
        self.title = title
        self.details = details
        self.expectedAt = expectedAt
    }
}

public struct MemoryExtraction: Equatable, Sendable {
    public var memories: [ExtractedMemory]
    public var futureEvents: [ExtractedFutureEvent]

    public init(
        memories: [ExtractedMemory] = [],
        futureEvents: [ExtractedFutureEvent] = []
    ) {
        self.memories = memories
        self.futureEvents = futureEvents
    }
}

public protocol MemoryCandidateExtracting: Sendable {
    func extract(
        from transcript: CallTranscript,
        at date: Date,
        calendar: Calendar
    ) -> MemoryExtraction
}

/// Conservative V1 extractor. It intentionally ignores unsupported language
/// instead of inventing facts. A future model-backed extractor can implement the
/// same protocol without coupling Memory to the realtime voice provider.
public struct ConservativeChineseMemoryExtractor: MemoryCandidateExtracting {
    private let futureTitles = ["面试", "考试", "答辩", "手术", "复诊", "出差", "旅行", "约会", "搬家", "入职"]

    public init() {}

    public func extract(
        from transcript: CallTranscript,
        at date: Date,
        calendar: Calendar
    ) -> MemoryExtraction {
        var result = MemoryExtraction()

        for (index, turn) in transcript.turns.enumerated() where turn.role == .user {
            let text = Self.clean(turn.text)
            guard !text.isEmpty else { continue }
            let nextCompanionResponse = transcript.turns.dropFirst(index + 1)
                .first { $0.role == .companion }
            let companionProvidedSupport = nextCompanionResponse.map {
                Self.isSubstantiveCompanionResponse($0.text)
            } ?? false

            if let boundary = Self.capture(
                in: text,
                pattern: "(?:以后)?(?:别|不要|不许)(?:再)?叫我([^，。！？\\s]{1,12}?)(?:了)?(?:[，。！？]|$)"
            ) {
                result.memories.append(ExtractedMemory(
                    type: .preferenceBoundary,
                    content: "用户不希望被称为“\(boundary)”。",
                    importance: 0.95
                ))
            }

            if let place = Self.capture(
                in: text,
                pattern: "我(?:现在)?在([^，。！？\\s]{2,12})(?:工作|上班)"
            ) {
                result.memories.append(ExtractedMemory(
                    type: .userFact,
                    content: "用户在\(place)工作。",
                    importance: 0.82
                ))
            }
            if let place = Self.capture(
                in: text,
                pattern: "我(?:现在)?(?:住在|在)([^，。！？\\s]{2,12})(?:生活|居住)"
            ) {
                result.memories.append(ExtractedMemory(
                    type: .userFact,
                    content: "用户在\(place)生活。",
                    importance: 0.8
                ))
            }

            if let dislike = Self.capture(
                in: text,
                pattern: "我(?:很|特别)?不喜欢([^，。！？]{1,16})"
            ) {
                result.memories.append(ExtractedMemory(
                    type: .preferenceBoundary,
                    content: "用户不喜欢\(dislike)。",
                    importance: 0.78
                ))
            }
            if let preference = Self.capture(
                in: text,
                pattern: "我(?:一直|很|特别)?喜欢([^，。！？]{1,16})"
            ), !["你", "你的"].contains(preference) {
                result.memories.append(ExtractedMemory(
                    type: .longTerm,
                    content: "用户喜欢\(preference)。",
                    importance: 0.7
                ))
            }

            let isPureCancellation = [
                "取消了", "取消啦", "不去了", "不用去了"
            ].contains { text.contains($0) } && ![
                "改期了", "改到", "推迟到", "提前到"
            ].contains { text.contains($0) }
            guard let title = futureTitles.first(where: { text.contains($0) }),
                  Self.containsFutureTime(in: text),
                  !isPureCancellation else {
                if Self.containsEmotion(in: text) {
                    result.memories.append(ExtractedMemory(
                        type: .recent,
                        content: Self.emotionSummary(text, eventTitle: nil),
                        importance: 0.66
                    ))
                }
                continue
            }

            let expectedAt = Self.expectedDate(from: text, now: date, calendar: calendar)
            let dateDescription = Self.dayPeriodText(expectedAt, source: text, calendar: calendar)
            result.futureEvents.append(ExtractedFutureEvent(
                title: title,
                details: "用户计划在\(dateDescription)进行\(title)。",
                expectedAt: expectedAt
            ))
            result.memories.append(ExtractedMemory(
                type: .futureEvent,
                content: "用户在\(dateDescription)有\(title)。",
                importance: 0.92
            ))
            if Self.containsEmotion(in: text) {
                result.memories.append(ExtractedMemory(
                    type: .recent,
                    content: Self.emotionSummary(text, eventTitle: title),
                    importance: 0.78
                ))
                if companionProvidedSupport {
                    result.memories.append(ExtractedMemory(
                        type: .sharedExperience,
                        content: "TA曾在用户\(title)前陪用户聊过，并陪伴用户面对当时的紧张情绪。",
                        importance: 0.88
                    ))
                }
            }
        }
        return result
    }

    private static func containsFutureTime(in text: String) -> Bool {
        ["明天", "后天", "下周", "下个月", "过几天", "这周末"].contains { text.contains($0) }
    }

    private static func containsEmotion(in text: String) -> Bool {
        ["紧张", "焦虑", "担心", "害怕", "难过", "期待", "开心"].contains { text.contains($0) }
    }

    private static func isSubstantiveCompanionResponse(_ text: String) -> Bool {
        let value = clean(text).filter { !"，。！？、,.!?“”\"'".contains($0) }
        guard !["", "喂", "嗯", "啊", "哦", "还在吗"].contains(value) else { return false }
        return value.count >= 4
            || ["陪你", "我在", "别怕", "慢慢来", "聊聊", "听着"].contains {
                value.contains($0)
            }
    }

    private static func emotionSummary(_ text: String, eventTitle: String?) -> String {
        let emotion: String
        if text.contains("紧张") { emotion = "有些紧张" }
        else if text.contains("焦虑") { emotion = "有些焦虑" }
        else if text.contains("担心") { emotion = "有些担心" }
        else if text.contains("害怕") { emotion = "有些害怕" }
        else if text.contains("难过") { emotion = "有些难过" }
        else if text.contains("期待") { emotion = "很期待" }
        else { emotion = "感到开心" }
        if let eventTitle { return "用户对即将到来的\(eventTitle)\(emotion)。" }
        return "用户最近\(emotion)。"
    }

    private static func expectedDate(from text: String, now: Date, calendar: Calendar) -> Date? {
        let dayOffset: Int
        if text.contains("后天") { dayOffset = 2 }
        else if text.contains("明天") { dayOffset = 1 }
        else if text.contains("这周末") {
            let weekday = calendar.component(.weekday, from: now)
            dayOffset = max(1, 7 - weekday)
        } else if text.contains("下周") { dayOffset = 7 }
        else if text.contains("下个月") {
            return calendar.date(byAdding: .month, value: 1, to: now)
        } else { return nil }

        guard let day = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: now)) else {
            return nil
        }
        let hour = text.contains("上午") ? 10 : text.contains("晚上") ? 19 : text.contains("下午") ? 15 : 12
        return calendar.date(byAdding: .hour, value: hour, to: day)
    }

    private static func dayPeriodText(_ date: Date?, source: String, calendar: Calendar) -> String {
        guard let date else { return "未来计划时间" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let period = source.contains("上午") ? "上午" : source.contains("下午") ? "下午" : source.contains("晚上") ? "晚上" : ""
        return formatter.string(from: date) + period
    }

    private static func capture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                in: text,
                range: NSRange(text.startIndex..., in: text)
              ),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else { return nil }
        let value = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func clean(_ value: String) -> String {
        value.replacingOccurrences(of: "\u{0000}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct MemoryProcessingResult: Equatable, Sendable {
    public var insertedMemories = 0
    public var mergedMemories = 0
    public var insertedFutureEvents = 0
    public var completedFutureEvents = 0
    public var cancelledFutureEvents = 0
    public var expiredFutureEvents = 0

    public init() {}
}

@MainActor
public final class MemoryProcessor {
    private let memoryRepository: any MemoryRepository
    private let futureEventRepository: any FutureEventRepository
    private let extractor: any MemoryCandidateExtracting
    private let calendar: Calendar

    public init(
        memoryRepository: any MemoryRepository,
        futureEventRepository: any FutureEventRepository,
        extractor: any MemoryCandidateExtracting = ConservativeChineseMemoryExtractor(),
        calendar: Calendar = .current
    ) {
        self.memoryRepository = memoryRepository
        self.futureEventRepository = futureEventRepository
        self.extractor = extractor
        self.calendar = calendar
    }

    @discardableResult
    public func process(
        transcript: CallTranscript,
        relationshipEvents: [RelationshipEvent] = [],
        at date: Date = .now
    ) throws -> MemoryProcessingResult {
        var result = MemoryProcessingResult()
        var generated = try resolveFutureEvents(
            taId: transcript.taId,
            transcript: transcript,
            at: date,
            result: &result
        )

        let extraction = extractor.extract(from: transcript, at: date, calendar: calendar)
        generated.append(contentsOf: extraction.memories)
        generated.append(contentsOf: relationshipEvents
            .filter { $0.sourceCallId == transcript.callId }
            .map {
                ExtractedMemory(
                    type: .relationship,
                    content: "关系节点：\(Self.clean($0.summary))",
                    importance: $0.fromState == $0.toState ? 0.78 : 0.96
                )
            })

        for candidate in generated {
            if try mergeOrInsert(
                candidate,
                taId: transcript.taId,
                callId: transcript.callId,
                at: date
            ) {
                result.insertedMemories += 1
            } else {
                result.mergedMemories += 1
            }
        }

        for candidate in extraction.futureEvents {
            if try mergeOrInsertFutureEvent(
                candidate,
                taId: transcript.taId,
                callId: transcript.callId,
                at: date
            ) {
                result.insertedFutureEvents += 1
            }
        }
        return result
    }

    private func mergeOrInsert(
        _ candidate: ExtractedMemory,
        taId: UUID,
        callId: UUID,
        at date: Date
    ) throws -> Bool {
        let existing = try memoryRepository.fetch(for: taId, types: nil)
        let key = Self.key(candidate.content)

        if candidate.type == .preferenceBoundary,
           let nickname = Self.quotedValue(candidate.content),
           let conflict = existing.first(where: {
               $0.type == .preferenceBoundary && $0.content.contains(nickname)
           }) {
            conflict.content = candidate.content
            conflict.importance = max(conflict.importance, candidate.importance)
            conflict.sourceCallId = callId
            conflict.updatedAt = date
            try memoryRepository.save(conflict)
            return false
        }

        if let duplicate = existing.first(where: {
            Self.compatible($0.type, candidate.type) && Self.key($0.content) == key
        }) {
            guard duplicate.sourceCallId != callId else { return false }
            duplicate.importance = min(1, max(duplicate.importance, candidate.importance) + 0.04)
            if duplicate.type == .recent, duplicate.sourceCallId != callId {
                duplicate.type = .longTerm
            }
            // The source tracks the most recent call that materially merged this
            // memory. Updating it makes a retry of that same post-call pipeline
            // idempotent instead of increasing importance a second time.
            duplicate.sourceCallId = callId
            duplicate.updatedAt = date
            try memoryRepository.save(duplicate)
            return false
        }

        try memoryRepository.save(Memory(
            taId: taId,
            type: candidate.type,
            content: Self.clean(candidate.content),
            importance: candidate.importance,
            sourceCallId: callId,
            createdAt: date,
            updatedAt: date
        ))
        return true
    }

    private func mergeOrInsertFutureEvent(
        _ candidate: ExtractedFutureEvent,
        taId: UUID,
        callId: UUID,
        at date: Date
    ) throws -> Bool {
        let pending = try futureEventRepository.fetchPending(for: taId)
        if let duplicate = pending.first(where: {
            Self.key($0.title) == Self.key(candidate.title)
                && Self.sameDay($0.expectedAt, candidate.expectedAt, calendar: calendar)
        }) {
            duplicate.details = candidate.details
            duplicate.expectedAt = candidate.expectedAt ?? duplicate.expectedAt
            try futureEventRepository.save(duplicate)
            return false
        }
        try futureEventRepository.save(FutureEvent(
            taId: taId,
            title: candidate.title,
            details: candidate.details,
            expectedAt: candidate.expectedAt,
            sourceCallId: callId,
            createdAt: date
        ))
        return true
    }

    private func resolveFutureEvents(
        taId: UUID,
        transcript: CallTranscript,
        at date: Date,
        result: inout MemoryProcessingResult
    ) throws -> [ExtractedMemory] {
        let pending = try futureEventRepository.fetchPending(for: taId)
        var generated: [ExtractedMemory] = []

        for event in pending {
            if let expectedAt = event.expectedAt,
               expectedAt < calendar.date(byAdding: .day, value: -7, to: date) ?? date {
                event.status = .expired
                event.resolvedAt = date
                try futureEventRepository.save(event)
                result.expiredFutureEvents += 1
                continue
            }

            let allUserText = transcript.turns
                .filter { $0.role == .user }
                .map(\.text)
                .joined(separator: " ")
            if allUserText.contains(event.title),
               Self.containsAny(allUserText, [
                   "取消了", "取消啦", "不去了", "改期了", "改到", "推迟到", "提前到", "不用去了"
               ]) {
                event.status = .cancelled
                event.resolvedAt = date
                try futureEventRepository.save(event)
                result.cancelledFutureEvents += 1
                generated.append(ExtractedMemory(
                    type: .recent,
                    content: "用户原定的\(event.title)已取消或改期。",
                    importance: 0.72
                ))
                continue
            }

            guard let answer = Self.answerAfterFollowUp(for: event, in: transcript.turns) else { continue }
            event.status = .completed
            event.resolvedAt = date
            try futureEventRepository.save(event)
            result.completedFutureEvents += 1
            generated.append(ExtractedMemory(
                type: .sharedExperience,
                content: Self.followUpSummary(title: event.title, answer: answer),
                importance: 0.9
            ))
        }
        return generated
    }

    private static func answerAfterFollowUp(
        for event: FutureEvent,
        in turns: [ConversationTurn]
    ) -> String? {
        for (index, turn) in turns.enumerated() where turn.role == .companion {
            guard turn.text.contains(event.title),
                  containsAny(turn.text, ["怎么样", "如何", "顺利吗", "结果", "后来"]) else { continue }
            return turns.dropFirst(index + 1).first(where: {
                $0.role == .user && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            })?.text
        }
        return nil
    }

    private static func followUpSummary(title: String, answer: String) -> String {
        let outcome: String
        if containsAny(answer, ["顺利", "过了", "通过", "不错", "还行", "挺好"]) {
            outcome = "进展比较顺利"
        } else if containsAny(answer, ["没过", "失败", "不顺", "糟糕", "没发挥好"]) {
            outcome = "进展不太顺利"
        } else {
            outcome = "已有了后续结果"
        }
        return "用户的\(title)\(outcome)，TA记得并在之后自然追问了这件事。"
    }

    private static func sameDay(_ lhs: Date?, _ rhs: Date?, calendar: Calendar) -> Bool {
        switch (lhs, rhs) {
        case let (lhs?, rhs?): calendar.isDate(lhs, inSameDayAs: rhs)
        case (nil, nil): true
        default: false
        }
    }

    private static func quotedValue(_ text: String) -> String? {
        guard let start = text.firstIndex(of: "“"),
              let end = text[start...].firstIndex(of: "”"), start < end else { return nil }
        return String(text[text.index(after: start)..<end])
    }

    private static func key(_ value: String) -> String {
        clean(value).lowercased().filter { !$0.isWhitespace && !"，。！？、,.!?“”\"'".contains($0) }
    }

    private static func compatible(_ lhs: MemoryType, _ rhs: MemoryType) -> Bool {
        if lhs == rhs { return true }
        return Set([lhs, rhs]) == Set([.recent, .longTerm])
    }

    private static func clean(_ value: String) -> String {
        value.replacingOccurrences(of: "\u{0000}", with: "")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func containsAny(_ text: String, _ phrases: [String]) -> Bool {
        phrases.contains { text.contains($0) }
    }
}

public struct RetrievedMemoryContext {
    public let memories: [Memory]
    public let futureEvents: [FutureEvent]

    public init(memories: [Memory], futureEvents: [FutureEvent]) {
        self.memories = memories
        self.futureEvents = futureEvents
    }
}

@MainActor
public final class MemoryRetrievalService {
    private let memoryRepository: any MemoryRepository
    private let futureEventRepository: any FutureEventRepository
    private let calendar: Calendar

    public init(
        memoryRepository: any MemoryRepository,
        futureEventRepository: any FutureEventRepository,
        calendar: Calendar = .current
    ) {
        self.memoryRepository = memoryRepository
        self.futureEventRepository = futureEventRepository
        self.calendar = calendar
    }

    public func context(
        for taId: UUID,
        query: String? = nil,
        at date: Date = .now,
        memoryLimit: Int = 8,
        futureEventLimit: Int = 5
    ) throws -> RetrievedMemoryContext {
        let pending = try futureEventRepository.fetchPending(for: taId)
        var activeFutureEvents: [FutureEvent] = []
        for event in pending {
            if let expectedAt = event.expectedAt,
               expectedAt < calendar.date(byAdding: .day, value: -7, to: date) ?? date {
                event.status = .expired
                event.resolvedAt = date
                try futureEventRepository.save(event)
            } else {
                activeFutureEvents.append(event)
            }
        }

        let all = try memoryRepository.fetch(for: taId, types: nil)
        let normalizedQuery = query?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasQuery = normalizedQuery?.isEmpty == false
        let ranked = all.compactMap { memory -> (memory: Memory, score: Double)? in
            let relevance = relevance(of: memory.content, to: normalizedQuery)
            guard !hasQuery || relevance > 0 else { return nil }
            return (memory, score(memory, relevance: relevance, at: date))
        }
        let selected = ranked
            .sorted { $0.score > $1.score }
            .map(\.memory)
            .prefix(max(0, memoryLimit))
        let memories = Array(selected)
        try memoryRepository.markReferenced(memories, at: date)
        return RetrievedMemoryContext(
            memories: memories,
            futureEvents: Array(activeFutureEvents.prefix(max(0, futureEventLimit)))
        )
    }

    private func score(_ memory: Memory, relevance: Double, at date: Date) -> Double {
        let ageDays = max(0, date.timeIntervalSince(memory.updatedAt) / 86_400)
        let recency = 1 / (1 + ageDays / 14)
        let typeWeight: Double = switch memory.type {
        case .sharedExperience: 0.24
        case .relationship, .preferenceBoundary: 0.22
        case .futureEvent: 0.2
        case .userFact, .longTerm: 0.16
        case .recent: 0.14
        }
        return memory.importance * 0.58 + recency * 0.18 + typeWeight + relevance
    }

    /// Builds conservative lexical signatures without treating one shared Chinese
    /// character as relevance. ASCII words must match as whole words; CJK text
    /// must share a meaningful two-character sequence.
    private func relevance(of content: String, to query: String?) -> Double {
        guard let query, !query.isEmpty else { return 0 }
        let matches = searchTerms(in: content).intersection(searchTerms(in: query))
        guard !matches.isEmpty else { return 0 }
        return min(0.36, 0.18 + Double(matches.count - 1) * 0.03)
    }

    private func searchTerms(in text: String) -> Set<String> {
        enum ChunkKind { case ascii, nonASCII }

        let stopTerms: Set<String> = [
            "一个", "不是", "什么", "今天", "他们", "你们", "怎么", "我们",
            "事情", "用户", "明天", "这个", "那个", "觉得"
        ]
        var terms: Set<String> = []
        var chunk: [Character] = []
        var kind: ChunkKind?

        func flush() {
            guard let kind, !chunk.isEmpty else {
                chunk.removeAll(keepingCapacity: true)
                return
            }
            switch kind {
            case .ascii:
                if chunk.count >= 2 { terms.insert(String(chunk)) }
            case .nonASCII:
                guard chunk.count >= 2 else { break }
                for index in 0 ..< chunk.count - 1 {
                    let term = String(chunk[index ... index + 1])
                    if !stopTerms.contains(term) { terms.insert(term) }
                }
            }
            chunk.removeAll(keepingCapacity: true)
        }

        for character in text.lowercased() {
            let scalars = character.unicodeScalars
            let isWord = scalars.allSatisfy {
                CharacterSet.alphanumerics.contains($0)
            }
            guard isWord else {
                flush()
                kind = nil
                continue
            }
            let nextKind: ChunkKind = scalars.allSatisfy { $0.value < 128 }
                ? .ascii
                : .nonASCII
            if let kind, kind != nextKind { flush() }
            kind = nextKind
            chunk.append(character)
        }
        flush()
        return terms
    }
}
