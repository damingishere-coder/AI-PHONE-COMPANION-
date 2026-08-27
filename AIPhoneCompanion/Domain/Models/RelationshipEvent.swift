import Foundation
import SwiftData

@Model
public final class RelationshipEvent {
    @Attribute(.unique) public var id: UUID
    public var taId: UUID
    public var type: String
    public var fromState: String
    public var toState: String
    public var summary: String
    public var sourceCallId: UUID?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        taId: UUID,
        type: String,
        fromState: String,
        toState: String,
        summary: String,
        sourceCallId: UUID? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.taId = taId
        self.type = type
        self.fromState = fromState
        self.toState = toState
        self.summary = summary
        self.sourceCallId = sourceCallId
        self.createdAt = createdAt
    }
}
