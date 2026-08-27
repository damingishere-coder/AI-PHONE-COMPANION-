#if COMMAND_LINE_VALIDATION
import Foundation

public final class CompanionTA {
    public var id: UUID
    public var name: String
    public var initial: String
    public var avatarBackground: String
    public var virtualPhoneNumber: String
    public var voiceId: String
    public var identityDescription: String
    public var persona: String
    public var relationshipState: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        initial: String,
        avatarBackground: String,
        virtualPhoneNumber: String,
        voiceId: String,
        identityDescription: String,
        persona: String = "",
        relationshipState: String,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.initial = initial
        self.avatarBackground = avatarBackground
        self.virtualPhoneNumber = virtualPhoneNumber
        self.voiceId = voiceId
        self.identityDescription = identityDescription
        self.persona = persona
        self.relationshipState = relationshipState
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum CallEndReason: String, Codable, CaseIterable, Sendable {
    case userEnded, companionEnded, silenceTimeout, networkFailure
    case providerFailure, audioFailure, maximumDuration
}

public final class CallRecord {
    public var id: UUID
    public var taId: UUID
    public var startedAt: Date
    public var endedAt: Date?
    public var duration: TimeInterval
    public var endReasonRawValue: String?
    public var reconnectCount: Int
    public var transcriptRef: String?
    public var endReason: CallEndReason? {
        get { endReasonRawValue.flatMap(CallEndReason.init(rawValue:)) }
        set { endReasonRawValue = newValue?.rawValue }
    }

    public init(
        id: UUID = UUID(), taId: UUID, startedAt: Date = .now,
        endedAt: Date? = nil, duration: TimeInterval = 0,
        endReason: CallEndReason? = nil, reconnectCount: Int = 0,
        transcriptRef: String? = nil
    ) {
        self.id = id
        self.taId = taId
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.duration = duration
        self.endReasonRawValue = endReason?.rawValue
        self.reconnectCount = reconnectCount
        self.transcriptRef = transcriptRef
    }
}

public enum MemoryType: String, Codable, CaseIterable, Sendable {
    case userFact, sharedExperience, recent, longTerm, futureEvent
    case relationship, preferenceBoundary
}

public final class Memory {
    public var id: UUID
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
        id: UUID = UUID(), taId: UUID, type: MemoryType, content: String,
        importance: Double, sourceCallId: UUID? = nil, createdAt: Date = .now,
        updatedAt: Date = .now, lastReferencedAt: Date? = nil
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

public enum FutureEventStatus: String, Codable, CaseIterable, Sendable {
    case pending, completed, expired, cancelled
}

public final class FutureEvent {
    public var id: UUID
    public var taId: UUID
    public var title: String
    public var details: String
    public var expectedAt: Date?
    public var statusRawValue: String
    public var sourceCallId: UUID?
    public var createdAt: Date
    public var resolvedAt: Date?
    public var status: FutureEventStatus {
        get { FutureEventStatus(rawValue: statusRawValue) ?? .pending }
        set { statusRawValue = newValue.rawValue }
    }

    public init(
        id: UUID = UUID(), taId: UUID, title: String, details: String,
        expectedAt: Date?, status: FutureEventStatus = .pending,
        sourceCallId: UUID? = nil, createdAt: Date = .now,
        resolvedAt: Date? = nil
    ) {
        self.id = id
        self.taId = taId
        self.title = title
        self.details = details
        self.expectedAt = expectedAt
        self.statusRawValue = status.rawValue
        self.sourceCallId = sourceCallId
        self.createdAt = createdAt
        self.resolvedAt = resolvedAt
    }
}

public final class RelationshipEvent {
    public var id: UUID
    public var taId: UUID
    public var type: String
    public var fromState: String
    public var toState: String
    public var summary: String
    public var sourceCallId: UUID?
    public var createdAt: Date

    public init(
        id: UUID = UUID(), taId: UUID, type: String, fromState: String,
        toState: String, summary: String, sourceCallId: UUID? = nil,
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
#endif
