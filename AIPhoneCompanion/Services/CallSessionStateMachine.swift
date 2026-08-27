import Foundation

public enum CallPhase: Equatable, Sendable {
    case idle
    case ringing
    case connected
    case ended(CallEndReason)
}

public struct CallSessionStateMachine {
    public let callId: UUID
    public let taId: UUID
    public private(set) var phase: CallPhase = .idle
    public private(set) var startedAt: Date?
    public private(set) var connectedAt: Date?
    public private(set) var endedAt: Date?
    public private(set) var isMuted = false
    public private(set) var isSpeakerEnabled = false
    public private(set) var reconnectCount = 0

    public init(callId: UUID = UUID(), taId: UUID) {
        self.callId = callId
        self.taId = taId
    }

    public mutating func start(at date: Date = .now) {
        guard phase == .idle else { return }
        startedAt = date
        phase = .ringing
    }

    public mutating func connect(at date: Date = .now) {
        guard phase == .ringing else { return }
        connectedAt = date
        phase = .connected
    }

    public mutating func toggleMute() {
        guard phase == .connected else { return }
        isMuted.toggle()
    }

    public mutating func toggleSpeaker() {
        guard phase == .connected else { return }
        isSpeakerEnabled.toggle()
    }

    public mutating func recordSuccessfulReconnect() {
        guard phase == .connected else { return }
        reconnectCount += 1
    }

    @discardableResult
    public mutating func end(
        reason: CallEndReason,
        at date: Date = .now
    ) -> CallRecord? {
        guard startedAt != nil, !isEnded else { return nil }
        endedAt = date
        phase = .ended(reason)
        return makeRecord(reason: reason, endedAt: date)
    }

    public func elapsed(at date: Date = .now) -> TimeInterval {
        guard let connectedAt else { return 0 }
        return max(0, (endedAt ?? date).timeIntervalSince(connectedAt))
    }

    public var isEnded: Bool {
        if case .ended = phase { return true }
        return false
    }

    private func makeRecord(reason: CallEndReason, endedAt: Date) -> CallRecord {
        CallRecord(
            id: callId,
            taId: taId,
            startedAt: startedAt ?? endedAt,
            endedAt: endedAt,
            duration: elapsed(at: endedAt),
            endReason: reason,
            reconnectCount: reconnectCount
        )
    }
}
