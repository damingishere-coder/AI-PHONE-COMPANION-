import Foundation
#if !COMMAND_LINE_VALIDATION
import SwiftData

@MainActor
public final class SwiftDataTARepository: TARepository {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func fetchActive() throws -> CompanionTA? {
        var descriptor = FetchDescriptor<CompanionTA>(
            sortBy: [SortDescriptor(\.createdAt)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    public func fetchAll() throws -> [CompanionTA] {
        try context.fetch(
            FetchDescriptor(sortBy: [SortDescriptor(\.createdAt)])
        )
    }

    public func save(_ companion: CompanionTA) throws {
        if companion.modelContext == nil {
            context.insert(companion)
        }
        companion.updatedAt = .now
        try context.save()
    }

    public func delete(_ companion: CompanionTA) throws {
        context.delete(companion)
        try context.save()
    }
}

@MainActor
public final class SwiftDataCallRecordRepository: CallRecordRepository {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func fetchRecent(limit: Int) throws -> [CallRecord] {
        var descriptor = FetchDescriptor<CallRecord>(
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = max(0, limit)
        return try context.fetch(descriptor)
    }

    public func save(_ record: CallRecord) throws {
        if record.modelContext == nil {
            context.insert(record)
        }
        try context.save()
    }
}

@MainActor
public final class SwiftDataMemoryRepository: MemoryRepository {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func fetch(for taId: UUID, types: Set<MemoryType>? = nil) throws -> [Memory] {
        let descriptor = FetchDescriptor<Memory>(
            predicate: #Predicate { $0.taId == taId },
            sortBy: [SortDescriptor(\.importance, order: .reverse)]
        )
        let memories = try context.fetch(descriptor)
        guard let types else { return memories }
        return memories.filter { types.contains($0.type) }
    }

    public func save(_ memory: Memory) throws {
        if memory.modelContext == nil {
            context.insert(memory)
        }
        memory.updatedAt = .now
        try context.save()
    }

    public func markReferenced(_ memories: [Memory], at date: Date) throws {
        for memory in memories { memory.lastReferencedAt = date }
        try context.save()
    }
}

@MainActor
public final class SwiftDataFutureEventRepository: FutureEventRepository {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func fetch(
        for taId: UUID,
        statuses: Set<FutureEventStatus>? = nil
    ) throws -> [FutureEvent] {
        let descriptor = FetchDescriptor<FutureEvent>(
            predicate: #Predicate { event in event.taId == taId },
            sortBy: [SortDescriptor(\.expectedAt), SortDescriptor(\.createdAt)]
        )
        let events = try context.fetch(descriptor)
        guard let statuses else { return events }
        return events.filter { statuses.contains($0.status) }
    }

    public func fetchPending(for taId: UUID) throws -> [FutureEvent] {
        try fetch(for: taId, statuses: [.pending])
    }

    public func save(_ event: FutureEvent) throws {
        if event.modelContext == nil {
            context.insert(event)
        }
        try context.save()
    }
}

@MainActor
public final class SwiftDataRelationshipEventRepository: RelationshipEventRepository {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func fetchHistory(for taId: UUID) throws -> [RelationshipEvent] {
        let descriptor = FetchDescriptor<RelationshipEvent>(
            predicate: #Predicate { $0.taId == taId },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        return try context.fetch(descriptor)
    }

    public func save(_ event: RelationshipEvent) throws {
        if event.modelContext == nil {
            context.insert(event)
        }
        try context.save()
    }

    public func saveEvolution(
        _ event: RelationshipEvent,
        updating companion: CompanionTA
    ) throws {
        if event.modelContext == nil { context.insert(event) }
        if companion.modelContext == nil { context.insert(companion) }
        companion.updatedAt = .now
        do {
            try context.save()
        } catch {
            // Do not leave an unsaved RelationshipEvent staged in the context;
            // a later unrelated save must never persist half an evolution.
            context.rollback()
            throw error
        }
    }
}
#else
@MainActor
public final class SwiftDataTARepository: TARepository {
    private let store: ValidationStore

    public init(context: ValidationStore) { store = context }

    public func fetchActive() throws -> CompanionTA? {
        store.companions.sorted { $0.createdAt < $1.createdAt }.first
    }

    public func fetchAll() throws -> [CompanionTA] {
        store.companions.sorted { $0.createdAt < $1.createdAt }
    }

    public func save(_ companion: CompanionTA) throws {
        companion.updatedAt = .now
        if let index = store.companions.firstIndex(where: { $0.id == companion.id }) {
            store.companions[index] = companion
        } else {
            store.companions.append(companion)
        }
    }

    public func delete(_ companion: CompanionTA) throws {
        store.companions.removeAll { $0.id == companion.id }
    }
}

@MainActor
public final class SwiftDataCallRecordRepository: CallRecordRepository {
    private let store: ValidationStore
    public init(context: ValidationStore) { store = context }

    public func fetchRecent(limit: Int) throws -> [CallRecord] {
        Array(store.calls.sorted { $0.startedAt > $1.startedAt }.prefix(max(0, limit)))
    }

    public func save(_ record: CallRecord) throws {
        if let index = store.calls.firstIndex(where: { $0.id == record.id }) {
            store.calls[index] = record
        } else {
            store.calls.append(record)
        }
    }
}

@MainActor
public final class SwiftDataMemoryRepository: MemoryRepository {
    private let store: ValidationStore
    public init(context: ValidationStore) { store = context }

    public func fetch(for taId: UUID, types: Set<MemoryType>? = nil) throws -> [Memory] {
        store.memories
            .filter { memory in
                memory.taId == taId && (types?.contains(memory.type) ?? true)
            }
            .sorted { $0.importance > $1.importance }
    }

    public func save(_ memory: Memory) throws {
        memory.updatedAt = .now
        if let index = store.memories.firstIndex(where: { $0.id == memory.id }) {
            store.memories[index] = memory
        } else {
            store.memories.append(memory)
        }
    }

    public func markReferenced(_ memories: [Memory], at date: Date) throws {
        for memory in memories { memory.lastReferencedAt = date }
    }
}

@MainActor
public final class SwiftDataFutureEventRepository: FutureEventRepository {
    private let store: ValidationStore
    public init(context: ValidationStore) { store = context }

    public func fetch(
        for taId: UUID,
        statuses: Set<FutureEventStatus>? = nil
    ) throws -> [FutureEvent] {
        store.futureEvents
            .filter { event in
                event.taId == taId && (statuses?.contains(event.status) ?? true)
            }
            .sorted {
                let lhs = $0.expectedAt ?? .distantFuture
                let rhs = $1.expectedAt ?? .distantFuture
                return lhs == rhs ? $0.createdAt < $1.createdAt : lhs < rhs
            }
    }

    public func fetchPending(for taId: UUID) throws -> [FutureEvent] {
        try fetch(for: taId, statuses: [.pending])
    }

    public func save(_ event: FutureEvent) throws {
        if let index = store.futureEvents.firstIndex(where: { $0.id == event.id }) {
            store.futureEvents[index] = event
        } else {
            store.futureEvents.append(event)
        }
    }
}

@MainActor
public final class SwiftDataRelationshipEventRepository: RelationshipEventRepository {
    private let store: ValidationStore
    public init(context: ValidationStore) { store = context }

    public func fetchHistory(for taId: UUID) throws -> [RelationshipEvent] {
        store.relationshipEvents
            .filter { $0.taId == taId }
            .sorted { $0.createdAt < $1.createdAt }
    }

    public func save(_ event: RelationshipEvent) throws {
        if let index = store.relationshipEvents.firstIndex(where: { $0.id == event.id }) {
            store.relationshipEvents[index] = event
        } else {
            store.relationshipEvents.append(event)
        }
    }

    public func saveEvolution(
        _ event: RelationshipEvent,
        updating companion: CompanionTA
    ) throws {
        try save(event)
        companion.updatedAt = .now
        if let index = store.companions.firstIndex(where: { $0.id == companion.id }) {
            store.companions[index] = companion
        } else {
            store.companions.append(companion)
        }
    }
}
#endif
