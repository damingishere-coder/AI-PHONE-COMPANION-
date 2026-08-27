import Foundation

@MainActor
public protocol TARepository {
    func fetchActive() throws -> CompanionTA?
    func fetchAll() throws -> [CompanionTA]
    func save(_ companion: CompanionTA) throws
    func delete(_ companion: CompanionTA) throws
}

@MainActor
public protocol CallRecordRepository {
    func fetchRecent(limit: Int) throws -> [CallRecord]
    func save(_ record: CallRecord) throws
}

@MainActor
public protocol MemoryRepository {
    func fetch(for taId: UUID, types: Set<MemoryType>?) throws -> [Memory]
    func save(_ memory: Memory) throws
    func markReferenced(_ memories: [Memory], at date: Date) throws
}

@MainActor
public protocol FutureEventRepository {
    func fetch(for taId: UUID, statuses: Set<FutureEventStatus>?) throws -> [FutureEvent]
    func fetchPending(for taId: UUID) throws -> [FutureEvent]
    func save(_ event: FutureEvent) throws
}

@MainActor
public protocol RelationshipEventRepository {
    func fetchHistory(for taId: UUID) throws -> [RelationshipEvent]
    func save(_ event: RelationshipEvent) throws
    func saveEvolution(_ event: RelationshipEvent, updating companion: CompanionTA) throws
}
