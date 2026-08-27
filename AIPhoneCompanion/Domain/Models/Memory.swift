import Foundation
import SwiftData

public enum MemoryType: String, Codable, CaseIterable, Sendable {
    case userFact
    case sharedExperience
    case recent
    case longTerm
    case futureEvent
    case relationship
    case preferenceBoundary
}

@Model
public final class Memory {
    @Attribute(.unique) public var id: UUID
    public var taId: UUID
    public var typeRawValue: String
    public var content: String
    public var importance: Double
    public var sourceCallId: UUID?
    public var createdAt: Date
    public var updatedAt: Date
    public var lastReferencedAt: Date?

    public var type: MemoryType {
        get { MemoryType(rawValue: typeRawValue) ?? .recent }
        set { typeRawValue = newValue.rawValue }
    }

    public init(
        id: UUID = UUID(),
        taId: UUID,
        type: MemoryType,
        content: String,
        importance: Double,
        sourceCallId: UUID? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        lastReferencedAt: Date? = nil
    ) {
        self.id = id
        self.taId = taId
        self.typeRawValue = type.rawValue
        self.content = content
        self.importance = min(max(importance, 0), 1)
        self.sourceCallId = sourceCallId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastReferencedAt = lastReferencedAt
    }
}
