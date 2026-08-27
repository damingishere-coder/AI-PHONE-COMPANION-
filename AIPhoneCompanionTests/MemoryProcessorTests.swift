import Foundation
import Testing
@testable import AIPhoneCompanionCore

@MainActor
struct MemoryProcessorTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }()

    private func transcript(
        callId: UUID = UUID(),
        taId: UUID,
        date: Date,
        turns: [(ConversationRole, String)]
    ) -> CallTranscript {
        CallTranscript(
            callId: callId,
            taId: taId,
            startedAt: date,
            endedAt: date.addingTimeInterval(1_200),
            turns: turns.enumerated().map { index, turn in
                ConversationTurn(
                    role: turn.0,
                    text: turn.1,
                    startedAt: date.addingTimeInterval(Double(index * 10)),
                    endedAt: date.addingTimeInterval(Double(index * 10 + 2))
                )
            }
        )
    }

    @Test("Day 1 extracts interview, emotion and shared companionship without duplicates")
    func dayOneExtraction() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let memoryRepository = SwiftDataMemoryRepository(context: container.mainContext)
        let eventRepository = SwiftDataFutureEventRepository(context: container.mainContext)
        let processor = MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        )
        let taId = UUID()
        let date = Date(timeIntervalSince1970: 1_785_715_200) // 2026-08-01 UTC
        let call = transcript(
            taId: taId,
            date: date,
            turns: [
                (.user, "我明天下午要去面试，有点紧张。"),
                (.companion, "嗯，紧张挺正常的，我陪你捋一捋。")
            ]
        )

        let first = try processor.process(transcript: call, at: call.endedAt)
        let memories = try memoryRepository.fetch(for: taId, types: nil)
        let event = try #require(eventRepository.fetchPending(for: taId).first)
        #expect(first.insertedMemories == 3)
        #expect(first.insertedFutureEvents == 1)
        #expect(memories.contains { $0.type == .futureEvent && $0.content.contains("面试") })
        #expect(memories.contains { $0.type == .recent && $0.content.contains("紧张") })
        #expect(memories.contains { $0.type == .sharedExperience && $0.content.contains("陪") })
        #expect(event.title == "面试")
        #expect(calendar.component(.hour, from: try #require(event.expectedAt)) == 15)

        let importance = memories.map(\.importance)
        _ = try processor.process(transcript: call, at: call.endedAt)
        #expect(try memoryRepository.fetch(for: taId, types: nil).count == 3)
        #expect(try eventRepository.fetchPending(for: taId).count == 1)
        #expect(try memoryRepository.fetch(for: taId, types: nil).map(\.importance) == importance)
    }

    @Test("A greeting alone is not promoted into a shared companionship memory")
    func greetingIsNotSharedExperience() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let memoryRepository = SwiftDataMemoryRepository(context: container.mainContext)
        let eventRepository = SwiftDataFutureEventRepository(context: container.mainContext)
        let taId = UUID()
        let date = Date(timeIntervalSince1970: 1_785_715_200)
        let call = transcript(
            taId: taId,
            date: date,
            turns: [
                (.companion, "喂？"),
                (.user, "我明天下午要去面试，有点紧张。")
            ]
        )

        _ = try MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).process(transcript: call, at: call.endedAt)

        let memories = try memoryRepository.fetch(for: taId, types: nil)
        #expect(memories.contains { $0.type == .futureEvent })
        #expect(memories.contains { $0.type == .recent && $0.content.contains("紧张") })
        #expect(!memories.contains { $0.type == .sharedExperience })
    }

    @Test("Day 2 injects pending context then completes it after a natural follow-up")
    func dayTwoFollowUp() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let memoryRepository = SwiftDataMemoryRepository(context: container.mainContext)
        let eventRepository = SwiftDataFutureEventRepository(context: container.mainContext)
        let processor = MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        )
        let taId = UUID()
        let dayOne = Date(timeIntervalSince1970: 1_785_715_200)
        let firstCall = transcript(
            taId: taId,
            date: dayOne,
            turns: [
                (.user, "我明天下午要去面试，有点紧张。"),
                (.companion, "先慢慢来，我在。")
            ]
        )
        _ = try processor.process(transcript: firstCall, at: firstCall.endedAt)

        let dayTwo = dayOne.addingTimeInterval(86_400)
        let context = try MemoryRetrievalService(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).context(for: taId, at: dayTwo)
        let ta = CompanionTA(
            id: taId,
            name: "志明",
            initial: "Z",
            avatarBackground: "#123456",
            virtualPhoneNumber: "13872815200",
            voiceId: "male-a",
            identityDescription: "老朋友",
            relationshipState: "朋友"
        )
        let instruction = PersonaInstructionBuilder().build(
            companion: ta,
            relationshipHistory: [],
            memories: context.memories,
            futureEvents: context.futureEvents,
            now: dayTwo,
            timeZone: calendar.timeZone
        )
        #expect(instruction.contains("Future Events"))
        #expect(instruction.contains("面试"))
        #expect(instruction.contains("自然追问"))

        let secondCall = transcript(
            taId: taId,
            date: dayTwo,
            turns: [
                (.user, "今天还挺累的。"),
                (.companion, "对了，你今天那个面试怎么样？"),
                (.user, "挺顺利的，应该过了。")
            ]
        )
        let result = try processor.process(transcript: secondCall, at: secondCall.endedAt)
        #expect(result.completedFutureEvents == 1)
        #expect(try eventRepository.fetchPending(for: taId).isEmpty)
        let completed = try eventRepository.fetch(for: taId, statuses: [.completed])
        #expect(completed.count == 1)
        #expect(try memoryRepository.fetch(for: taId, types: [.sharedExperience])
            .contains { $0.content.contains("自然追问") && $0.content.contains("顺利") })
    }

    @Test("Query retrieval excludes unrelated memories and references only real matches")
    func queryRetrievalIsLexicallyRelevant() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let memoryRepository = SwiftDataMemoryRepository(context: container.mainContext)
        let eventRepository = SwiftDataFutureEventRepository(context: container.mainContext)
        let taId = UUID()
        let relevant = Memory(
            taId: taId,
            type: .futureEvent,
            content: "用户明天下午要参加面试。",
            importance: 0.2
        )
        let unrelated = Memory(
            taId: taId,
            type: .longTerm,
            content: "用户喜欢在雨天喝咖啡。",
            importance: 1
        )
        try memoryRepository.save(relevant)
        try memoryRepository.save(unrelated)
        let referencedAt = Date(timeIntervalSince1970: 2_000_000_000)

        let context = try MemoryRetrievalService(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).context(for: taId, query: "面试准备", at: referencedAt)

        #expect(context.memories.map(\.id) == [relevant.id])
        #expect(relevant.lastReferencedAt == referencedAt)
        #expect(unrelated.lastReferencedAt == nil)
    }

    @Test("Natural-language nickname correction replaces a conflicting preference")
    func naturalCorrection() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let memoryRepository = SwiftDataMemoryRepository(context: container.mainContext)
        let eventRepository = SwiftDataFutureEventRepository(context: container.mainContext)
        let taId = UUID()
        try memoryRepository.save(Memory(
            taId: taId,
            type: .preferenceBoundary,
            content: "用户喜欢被称为“胖妞”。",
            importance: 0.7
        ))
        let call = transcript(
            taId: taId,
            date: Date(timeIntervalSince1970: 1_785_715_200),
            turns: [(.user, "以后别再叫我胖妞了。")]
        )

        _ = try MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).process(transcript: call, at: call.endedAt)

        let preferences = try memoryRepository.fetch(for: taId, types: [.preferenceBoundary])
        #expect(preferences.count == 1)
        #expect(preferences[0].content == "用户不希望被称为“胖妞”。")
        #expect(preferences[0].sourceCallId == call.callId)
    }

    @Test("Future events support cancelled and expired lifecycle states")
    func futureLifecycle() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let memoryRepository = SwiftDataMemoryRepository(context: container.mainContext)
        let eventRepository = SwiftDataFutureEventRepository(context: container.mainContext)
        let taId = UUID()
        let now = Date(timeIntervalSince1970: 1_785_715_200)
        try eventRepository.save(FutureEvent(
            taId: taId,
            title: "面试",
            details: "原计划面试",
            expectedAt: now.addingTimeInterval(86_400)
        ))
        try eventRepository.save(FutureEvent(
            taId: taId,
            title: "考试",
            details: "很久以前的考试",
            expectedAt: now.addingTimeInterval(-10 * 86_400)
        ))
        let call = transcript(
            taId: taId,
            date: now,
            turns: [
                (.user, "明天的面试取消了，不用去了。")
            ]
        )
        let result = try MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).process(transcript: call, at: call.endedAt)

        #expect(result.cancelledFutureEvents == 1)
        #expect(result.expiredFutureEvents == 1)
        #expect(result.insertedFutureEvents == 0)
        #expect(try eventRepository.fetchPending(for: taId).isEmpty)
        #expect(try eventRepository.fetch(for: taId, statuses: [.cancelled]).count == 1)
        #expect(try eventRepository.fetch(for: taId, statuses: [.expired]).count == 1)
    }

    @Test("Rescheduling cancels the old future event and creates one new pending date")
    func futureEventRescheduling() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let memoryRepository = SwiftDataMemoryRepository(context: container.mainContext)
        let eventRepository = SwiftDataFutureEventRepository(context: container.mainContext)
        let taId = UUID()
        let now = Date(timeIntervalSince1970: 1_785_715_200)
        try eventRepository.save(FutureEvent(
            taId: taId,
            title: "面试",
            details: "原定明天下午面试",
            expectedAt: calendar.date(byAdding: .day, value: 1, to: now)
        ))
        let call = transcript(
            taId: taId,
            date: now,
            turns: [(.user, "面试改到后天下午了。")]
        )

        let result = try MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).process(transcript: call, at: call.endedAt)

        #expect(result.cancelledFutureEvents == 1)
        #expect(result.insertedFutureEvents == 1)
        #expect(try eventRepository.fetch(for: taId, statuses: [.cancelled]).count == 1)
        let replacement = try #require(eventRepository.fetchPending(for: taId).first)
        #expect(calendar.component(.day, from: try #require(replacement.expectedAt))
            == calendar.component(.day, from: now.addingTimeInterval(2 * 86_400)))
        #expect(calendar.component(.hour, from: try #require(replacement.expectedAt)) == 15)
    }

    @Test("User facts, durable preferences and relationship moments use every P7 category path")
    func categoryCoverage() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let memoryRepository = SwiftDataMemoryRepository(context: container.mainContext)
        let eventRepository = SwiftDataFutureEventRepository(context: container.mainContext)
        let taId = UUID()
        let callId = UUID()
        let date = Date(timeIntervalSince1970: 1_785_715_200)
        let call = transcript(
            callId: callId,
            taId: taId,
            date: date,
            turns: [(.user, "我在深圳工作。我很喜欢手冲咖啡，但我不喜欢别人一直催我。")]
        )
        let relationship = RelationshipEvent(
            taId: taId,
            type: "romanceRejected",
            fromState: "朋友",
            toState: "朋友",
            summary: "用户提出改变关系，TA保持了边界。",
            sourceCallId: callId,
            createdAt: date
        )

        _ = try MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).process(transcript: call, relationshipEvents: [relationship], at: call.endedAt)

        let memories = try memoryRepository.fetch(for: taId, types: nil)
        #expect(memories.contains { $0.type == .userFact && $0.content == "用户在深圳工作。" })
        #expect(memories.contains { $0.type == .longTerm && $0.content.contains("手冲咖啡") })
        #expect(memories.contains { $0.type == .preferenceBoundary && $0.content.contains("催我") })
        #expect(memories.contains { $0.type == .relationship && $0.content.contains("保持了边界") })
    }

    @Test("Repeated recent information merges, gains importance and becomes long-term")
    func mergePromotion() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let memoryRepository = SwiftDataMemoryRepository(context: container.mainContext)
        let eventRepository = SwiftDataFutureEventRepository(context: container.mainContext)
        let processor = MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        )
        let taId = UUID()
        let dayOne = Date(timeIntervalSince1970: 1_785_715_200)
        let first = transcript(
            taId: taId,
            date: dayOne,
            turns: [(.user, "我最近有点紧张。")]
        )
        _ = try processor.process(transcript: first, at: first.endedAt)
        let original = try #require(memoryRepository.fetch(for: taId, types: nil).first)
        let originalImportance = original.importance

        let second = transcript(
            taId: taId,
            date: dayOne.addingTimeInterval(86_400),
            turns: [(.user, "我最近还是有点紧张。")]
        )
        _ = try processor.process(transcript: second, at: second.endedAt)

        let merged = try #require(memoryRepository.fetch(for: taId, types: nil).first)
        #expect(try memoryRepository.fetch(for: taId, types: nil).count == 1)
        #expect(merged.type == .longTerm)
        #expect(merged.importance > originalImportance)
        #expect(merged.sourceCallId == second.callId)

        let mergedImportance = merged.importance
        _ = try processor.process(transcript: second, at: second.endedAt)

        let replayed = try #require(memoryRepository.fetch(for: taId, types: nil).first)
        #expect(replayed.importance == mergedImportance)
        #expect(replayed.sourceCallId == second.callId)
    }
}
