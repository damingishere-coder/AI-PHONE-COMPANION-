import Foundation
import Testing
@testable import AIPhoneCompanionCore

@MainActor
struct PersistenceControllerTests {
    @Test("All V1 entity slots initialize in the command-line validation store")
    func initializesSchema() throws {
        _ = try PersistenceController.makeContainer(inMemory: true)
        #expect(PersistenceController.schemaEntityCount == 5)
    }

    @Test("A sample TA persists and can be fetched after saving")
    func persistsSampleTA() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataTARepository(context: container.mainContext)
        let id = UUID()
        let sample = CompanionTA(
            id: id,
            name: "志明",
            initial: "Z",
            avatarBackground: "#4A90E2",
            virtualPhoneNumber: "13872815200",
            voiceId: "male-a",
            identityDescription: "一个认识很多年的朋友",
            relationshipState: "朋友"
        )

        try repository.save(sample)

        let fetched = try repository.fetchActive()
        #expect(fetched?.id == id)
        #expect(fetched?.name == "志明")
        #expect(try repository.fetchAll().count == 1)
    }

    @Test("Core repositories persist related V1 records")
    func persistsCoreRecords() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let context = container.mainContext
        let taId = UUID()
        let callId = UUID()

        let callRepository = SwiftDataCallRecordRepository(context: context)
        let memoryRepository = SwiftDataMemoryRepository(context: context)
        let eventRepository = SwiftDataFutureEventRepository(context: context)
        let relationshipRepository = SwiftDataRelationshipEventRepository(context: context)

        try callRepository.save(CallRecord(id: callId, taId: taId))
        try memoryRepository.save(Memory(
            taId: taId,
            type: .sharedExperience,
            content: "一起聊过面试前的紧张。",
            importance: 0.9,
            sourceCallId: callId
        ))
        try eventRepository.save(FutureEvent(
            taId: taId,
            title: "面试",
            details: "明天下午的面试",
            expectedAt: .now.addingTimeInterval(86_400),
            sourceCallId: callId
        ))
        try relationshipRepository.save(RelationshipEvent(
            taId: taId,
            type: "relationship_changed",
            fromState: "朋友",
            toState: "亲密朋友",
            summary: "关系因持续交流变得更亲近。",
            sourceCallId: callId
        ))

        #expect(try callRepository.fetchRecent(limit: 10).count == 1)
        #expect(try memoryRepository.fetch(for: taId, types: nil).count == 1)
        #expect(try eventRepository.fetchPending(for: taId).count == 1)
        #expect(try relationshipRepository.fetchHistory(for: taId).count == 1)
    }

    @Test("Basic memory management deletes one selected memory")
    func deletesSelectedMemory() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataMemoryRepository(context: container.mainContext)
        let memory = Memory(
            taId: UUID(),
            type: .recent,
            content: "一条可删除的记忆。",
            importance: 0.5
        )
        try repository.save(memory)

        try LocalDataManager(context: container.mainContext).delete(memory: memory)
        #expect(try repository.fetch(for: memory.taId, types: nil).isEmpty)
    }

    @Test("Privacy reset removes every entity and every transcript file")
    func clearsAllLocalData() async throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let context = container.mainContext
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("taya-clear-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let transcriptStore = FileTranscriptStore(baseDirectory: directory)
        let taId = UUID()
        let callId = UUID()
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
        try SwiftDataTARepository(context: context).save(ta)
        try SwiftDataCallRecordRepository(context: context).save(CallRecord(id: callId, taId: taId))
        try SwiftDataMemoryRepository(context: context).save(Memory(
            taId: taId, type: .recent, content: "近期记忆", importance: 0.5
        ))
        try SwiftDataFutureEventRepository(context: context).save(FutureEvent(
            taId: taId, title: "面试", details: "明天", expectedAt: .now
        ))
        try SwiftDataRelationshipEventRepository(context: context).save(RelationshipEvent(
            taId: taId,
            type: "test",
            fromState: "朋友",
            toState: "朋友",
            summary: "测试"
        ))
        let transcript = CallTranscript(
            callId: callId,
            taId: taId,
            startedAt: .now,
            endedAt: .now,
            turns: []
        )
        let reference = try await transcriptStore.save(transcript)

        try await LocalDataManager(
            context: context,
            transcriptStore: transcriptStore
        ).deleteAll()

        #expect(try SwiftDataTARepository(context: context).fetchAll().isEmpty)
        #expect(try SwiftDataCallRecordRepository(context: context).fetchRecent(limit: 10).isEmpty)
        #expect(try SwiftDataMemoryRepository(context: context).fetch(for: taId, types: nil).isEmpty)
        #expect(try SwiftDataFutureEventRepository(context: context).fetch(for: taId, statuses: nil).isEmpty)
        #expect(try SwiftDataRelationshipEventRepository(context: context).fetchHistory(for: taId).isEmpty)
        await #expect(throws: (any Error).self) {
            try await transcriptStore.load(reference: reference)
        }
    }
}
