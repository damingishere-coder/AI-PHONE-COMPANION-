import Foundation
import Testing
@testable import AIPhoneCompanionCore

private struct AcceptanceAssets: TAAssetGenerating {
    func generate(for name: String) -> TAIdentityAssets {
        TAIdentityAssets(
            initial: "Z",
            avatarBackground: "#5B7CFA",
            virtualPhoneNumber: "13872815200"
        )
    }
}

@MainActor
struct V1AcceptanceStoryTests {
    @Test("Day 1 and Day 2 story preserves one TA and completes the remembered interview")
    func dayOneDayTwo() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let dayOne = Date(timeIntervalSince1970: 1_785_715_200)
        let dayTwo = dayOne.addingTimeInterval(86_400)
        let container = try PersistenceController.makeContainer(inMemory: true)
        let context = container.mainContext
        let taRepository = SwiftDataTARepository(context: context)
        let callRepository = SwiftDataCallRecordRepository(context: context)
        let memoryRepository = SwiftDataMemoryRepository(context: context)
        let eventRepository = SwiftDataFutureEventRepository(context: context)
        let transcriptDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("taya-v1-story-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: transcriptDirectory) }
        let transcriptStore = FileTranscriptStore(baseDirectory: transcriptDirectory)

        let companion = try TAOnboardingService(
            repository: taRepository,
            assetGenerator: AcceptanceAssets()
        ).createTA(from: CreateTARequest(
            identityDescription: "一个认识很多年的朋友",
            name: "志明",
            relationshipState: "朋友",
            voice: .maleA
        ))
        #expect(try taRepository.fetchAll().count == 1)
        #expect(companion.initial == "Z")
        #expect(companion.virtualPhoneNumber == "13872815200")
        #expect(RingCountPicker.pick(source: 1) == 2)
        #expect(RingCountPicker.pick(source: 2) == 3)

        var behavior = CallBehaviorEngine()
        behavior.connected(at: dayOne)
        #expect(behavior.actions(at: dayOne.addingTimeInterval(10)) == [.requestContextualNudge])

        let dayOneCallId = UUID()
        let dayOneTranscript = CallTranscript(
            callId: dayOneCallId,
            taId: companion.id,
            startedAt: dayOne,
            endedAt: dayOne.addingTimeInterval(1_303),
            turns: [
                ConversationTurn(
                    role: .companion,
                    text: "喂？",
                    startedAt: dayOne,
                    endedAt: dayOne.addingTimeInterval(1)
                ),
                ConversationTurn(
                    role: .user,
                    text: "我明天下午要去面试，有点紧张。",
                    startedAt: dayOne.addingTimeInterval(5),
                    endedAt: dayOne.addingTimeInterval(9)
                ),
                ConversationTurn(
                    role: .companion,
                    text: "嗯，我陪你慢慢聊。",
                    startedAt: dayOne.addingTimeInterval(10),
                    endedAt: dayOne.addingTimeInterval(12)
                )
            ]
        )
        let dayOneTranscriptRef = try await transcriptStore.save(dayOneTranscript)
        #expect(try await transcriptStore.load(reference: dayOneTranscriptRef) == dayOneTranscript)
        try callRepository.save(CallRecord(
            id: dayOneCallId,
            taId: companion.id,
            startedAt: dayOne,
            endedAt: dayOneTranscript.endedAt,
            duration: 1_303,
            endReason: .userEnded,
            transcriptRef: dayOneTranscriptRef
        ))
        _ = try MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).process(transcript: dayOneTranscript, at: dayOneTranscript.endedAt)

        #expect(try callRepository.fetchRecent(limit: 1).first?.duration == 1_303)
        #expect(try memoryRepository.fetch(for: companion.id, types: [.sharedExperience])
            .contains { $0.content.contains("面试前") })
        #expect(try eventRepository.fetchPending(for: companion.id).first?.title == "面试")

        let contextForDayTwo = try MemoryRetrievalService(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).context(for: companion.id, at: dayTwo)
        let instruction = PersonaInstructionBuilder().build(
            companion: companion,
            relationshipHistory: [],
            memories: contextForDayTwo.memories,
            futureEvents: contextForDayTwo.futureEvents,
            now: dayTwo,
            timeZone: calendar.timeZone
        )
        #expect(instruction.contains("你的名字是“志明”"))
        #expect(instruction.contains("面试"))
        #expect(instruction.contains("紧张"))

        let dayTwoTranscript = CallTranscript(
            callId: UUID(),
            taId: companion.id,
            startedAt: dayTwo,
            endedAt: dayTwo.addingTimeInterval(600),
            turns: [
                ConversationTurn(role: .companion, text: "喂？", startedAt: dayTwo, endedAt: dayTwo),
                ConversationTurn(role: .user, text: "今天有点累。", startedAt: dayTwo, endedAt: dayTwo),
                ConversationTurn(role: .companion, text: "对了，你今天那个面试怎么样？", startedAt: dayTwo, endedAt: dayTwo),
                ConversationTurn(role: .user, text: "挺顺利的，应该过了。", startedAt: dayTwo, endedAt: dayTwo)
            ]
        )
        let dayTwoTranscriptRef = try await transcriptStore.save(dayTwoTranscript)
        try callRepository.save(CallRecord(
            id: dayTwoTranscript.callId,
            taId: companion.id,
            startedAt: dayTwo,
            endedAt: dayTwoTranscript.endedAt,
            duration: 600,
            endReason: .userEnded,
            transcriptRef: dayTwoTranscriptRef
        ))
        _ = try MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository,
            calendar: calendar
        ).process(transcript: dayTwoTranscript, at: dayTwoTranscript.endedAt)

        #expect(try eventRepository.fetchPending(for: companion.id).isEmpty)
        #expect(try eventRepository.fetch(for: companion.id, statuses: [.completed]).count == 1)
        #expect(try memoryRepository.fetch(for: companion.id, types: [.sharedExperience])
            .contains { $0.content.contains("自然追问") && $0.content.contains("顺利") })
        #expect(try callRepository.fetchRecent(limit: 2).map(\.transcriptRef)
            == [dayTwoTranscriptRef, dayOneTranscriptRef])
        #expect(try taRepository.fetchAll().count == 1)
    }

    @Test("Longer-term relationship evolution preserves earlier shared history")
    func longerTermRelationship() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let context = container.mainContext
        let taRepository = SwiftDataTARepository(context: context)
        let memoryRepository = SwiftDataMemoryRepository(context: context)
        let eventRepository = SwiftDataFutureEventRepository(context: context)
        let relationshipRepository = SwiftDataRelationshipEventRepository(context: context)
        let companion = try TAOnboardingService(
            repository: taRepository,
            assetGenerator: AcceptanceAssets()
        ).createTA(from: CreateTARequest(
            identityDescription: "一个认识很多年的朋友",
            name: "志明",
            relationshipState: "朋友",
            voice: .maleA
        ))
        let originalSharedMemory = Memory(
            taId: companion.id,
            type: .sharedExperience,
            content: "用户面试前很紧张，TA曾陪用户聊过。",
            importance: 0.9,
            sourceCallId: UUID()
        )
        try memoryRepository.save(originalSharedMemory)

        let evolution = RelationshipEvolutionService(repository: relationshipRepository)
        var callIds: [UUID] = []
        for _ in 0 ..< 3 {
            let callId = UUID()
            callIds.append(callId)
            _ = try evolution.process(
                companion: companion,
                callId: callId,
                userUtterances: ["我觉得我好像挺喜欢你的。"],
                companionUtterances: ["我也越来越喜欢你了。"]
            )
        }

        #expect(companion.relationshipState == "暧昧")
        let history = try relationshipRepository.fetchHistory(for: companion.id)
        #expect(history.count == 3)
        #expect(history.last?.type == "naturalEvolution")

        let finalCallId = try #require(callIds.last)
        let finalDate = Date(timeIntervalSince1970: 1_786_060_800)
        let finalTranscript = CallTranscript(
            callId: finalCallId,
            taId: companion.id,
            startedAt: finalDate,
            endedAt: finalDate.addingTimeInterval(600),
            turns: [
                ConversationTurn(
                    role: .user,
                    text: "我觉得我好像挺喜欢你的。",
                    startedAt: finalDate,
                    endedAt: finalDate.addingTimeInterval(2)
                ),
                ConversationTurn(
                    role: .companion,
                    text: "我也越来越喜欢你了。",
                    startedAt: finalDate.addingTimeInterval(3),
                    endedAt: finalDate.addingTimeInterval(5)
                )
            ]
        )
        _ = try MemoryProcessor(
            memoryRepository: memoryRepository,
            futureEventRepository: eventRepository
        ).process(
            transcript: finalTranscript,
            relationshipEvents: history,
            at: finalTranscript.endedAt
        )

        let memories = try memoryRepository.fetch(for: companion.id, types: nil)
        #expect(memories.contains { $0.id == originalSharedMemory.id })
        #expect(memories.contains { $0.type == .relationship && $0.content.contains("暧昧") })
        let instruction = PersonaInstructionBuilder().build(
            companion: companion,
            relationshipHistory: history,
            memories: memories
        )
        #expect(instruction.contains("当前的关系是：“暧昧”"))
        #expect(instruction.contains("面试前很紧张"))
        #expect(instruction.contains("朋友 → 暧昧"))
    }
}
