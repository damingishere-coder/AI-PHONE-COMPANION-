import Foundation
import SwiftData

public enum CallEndReason: String, Codable, CaseIterable, Sendable {
    case userEnded
    case companionEnded
    case silenceTimeout
    case networkFailure
    case providerFailure
    case audioFailure
    case maximumDuration
}

@Model
public final class CallRecord {
    @Attribute(.unique) public var id: UUID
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
        id: UUID = UUID(),
        taId: UUID,
        startedAt: Date = .now,
        endedAt: Date? = nil,
        duration: TimeInterval = 0,
        endReason: CallEndReason? = nil,
        reconnectCount: Int = 0,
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
