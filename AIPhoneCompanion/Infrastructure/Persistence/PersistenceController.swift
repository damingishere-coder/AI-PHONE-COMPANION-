import Foundation
#if !COMMAND_LINE_VALIDATION
import SwiftData

public enum PersistenceController {
    public static let schema = Schema([
        CompanionTA.self,
        CallRecord.self,
        Memory.self,
        FutureEvent.self,
        RelationshipEvent.self
    ])
    public static var schemaEntityCount: Int { schema.entities.count }

    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            "AIPhoneCompanion",
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
#else
public final class ValidationStore {
    var companions: [CompanionTA] = []
    var calls: [CallRecord] = []
    var memories: [Memory] = []
    var futureEvents: [FutureEvent] = []
    var relationshipEvents: [RelationshipEvent] = []

    public let entityCount = 5

    public init() {}
}

public struct ValidationModelContainer {
    public let mainContext: ValidationStore

    public init(mainContext: ValidationStore = ValidationStore()) {
        self.mainContext = mainContext
    }
}

public enum PersistenceController {
    public static let schemaEntityCount = 5

    public static func makeContainer(inMemory: Bool = false) throws -> ValidationModelContainer {
        ValidationModelContainer()
    }
}
#endif
