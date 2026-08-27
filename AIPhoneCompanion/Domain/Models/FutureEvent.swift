import Foundation
import SwiftData

public enum FutureEventStatus: String, Codable, CaseIterable, Sendable {
    case pending
    case completed
    case expired
    case cancelled
}

@Model
public final class FutureEvent {
    @Attribute(.unique) public var id: UUID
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
        id: UUID = UUID(),
        taId: UUID,
        title: String,
        details: String,
        expectedAt: Date?,
        status: FutureEventStatus = .pending,
        sourceCallId: UUID? = nil,
        createdAt: Date = .now,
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
