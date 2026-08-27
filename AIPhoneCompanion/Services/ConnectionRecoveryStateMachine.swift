import Foundation

public struct ConnectionRecoveryPolicy: Equatable, Sendable {
    public let recoveryWindow: TimeInterval
    public let retryInterval: TimeInterval

    public init(recoveryWindow: TimeInterval = 10, retryInterval: TimeInterval = 1) {
        precondition(recoveryWindow > 0)
        precondition(retryInterval > 0)
        self.recoveryWindow = recoveryWindow
        self.retryInterval = retryInterval
    }

    public static let v1 = ConnectionRecoveryPolicy()
}

public enum ConnectionRecoveryDecision: Equatable, Sendable {
    case attempt(number: Int)
    case wait(TimeInterval)
    case giveUp
}

public struct ConnectionRecoveryStateMachine: Sendable {
    public let policy: ConnectionRecoveryPolicy
    public let startedAt: Date
    public private(set) var attemptCount = 0

    private var nextAttemptAt: Date

    public init(
        startedAt: Date = .now,
        policy: ConnectionRecoveryPolicy = .v1
    ) {
        self.startedAt = startedAt
        self.policy = policy
        nextAttemptAt = startedAt
    }

    public var deadline: Date {
        startedAt.addingTimeInterval(policy.recoveryWindow)
    }

    public mutating func nextDecision(at date: Date = .now) -> ConnectionRecoveryDecision {
        guard date < deadline else { return .giveUp }
        guard date >= nextAttemptAt else {
            return .wait(max(0, nextAttemptAt.timeIntervalSince(date)))
        }
        attemptCount += 1
        nextAttemptAt = date.addingTimeInterval(policy.retryInterval)
        return .attempt(number: attemptCount)
    }
}
