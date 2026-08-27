import Foundation
#if !COMMAND_LINE_VALIDATION
import SwiftData

@MainActor
public final class LocalDataManager {
    private let context: ModelContext
    private let transcriptStore: FileTranscriptStore

    public init(
        context: ModelContext,
        transcriptStore: FileTranscriptStore = .shared
    ) {
        self.context = context
        self.transcriptStore = transcriptStore
    }

    public func delete(memory: Memory) throws {
        context.delete(memory)
        try context.save()
    }

    public func deleteAll() async throws {
        // Remove private transcript files first. If the database save then fails,
        // stale opaque references remain harmless and a retry is still possible.
        try await transcriptStore.deleteAll()
        for model in try context.fetch(FetchDescriptor<CallRecord>()) { context.delete(model) }
        for model in try context.fetch(FetchDescriptor<Memory>()) { context.delete(model) }
        for model in try context.fetch(FetchDescriptor<FutureEvent>()) { context.delete(model) }
        for model in try context.fetch(FetchDescriptor<RelationshipEvent>()) { context.delete(model) }
        for model in try context.fetch(FetchDescriptor<CompanionTA>()) { context.delete(model) }
        try context.save()
    }
}
#else
@MainActor
public final class LocalDataManager {
    private let store: ValidationStore
    private let transcriptStore: FileTranscriptStore

    public init(
        context: ValidationStore,
        transcriptStore: FileTranscriptStore = .shared
    ) {
        store = context
        self.transcriptStore = transcriptStore
    }

    public func delete(memory: Memory) throws {
        store.memories.removeAll { $0.id == memory.id }
    }

    public func deleteAll() async throws {
        try await transcriptStore.deleteAll()
        store.calls.removeAll()
        store.memories.removeAll()
        store.futureEvents.removeAll()
        store.relationshipEvents.removeAll()
        store.companions.removeAll()
    }
}
#endif
