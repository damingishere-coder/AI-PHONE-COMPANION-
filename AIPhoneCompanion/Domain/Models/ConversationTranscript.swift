import Foundation

public enum ConversationRole: String, Codable, Sendable {
    case user
    case companion
}

public struct ConversationTurn: Codable, Equatable, Sendable {
    public let role: ConversationRole
    public let text: String
    public let startedAt: Date
    public let endedAt: Date

    public init(
        role: ConversationRole,
        text: String,
        startedAt: Date,
        endedAt: Date
    ) {
        self.role = role
        self.text = text
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}

public struct CallTranscript: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let callId: UUID
    public let taId: UUID
    public let startedAt: Date
    public let endedAt: Date
    public let turns: [ConversationTurn]

    public init(
        schemaVersion: Int = 1,
        callId: UUID,
        taId: UUID,
        startedAt: Date,
        endedAt: Date,
        turns: [ConversationTurn]
    ) {
        self.schemaVersion = schemaVersion
        self.callId = callId
        self.taId = taId
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.turns = turns
    }
}

/// Coalesces provider transcript fragments without exposing provider-specific
/// wire types to Memory, Relationship, Call UI, or persistence.
public struct TranscriptAccumulator: Sendable {
    private struct Pending: Sendable {
        var text: String
        let startedAt: Date
        var endedAt: Date
    }

    private var finalized: [ConversationTurn] = []
    private var pending: [ConversationRole: Pending] = [:]

    public init() {}

    public mutating func receive(
        role: ConversationRole,
        fragment: String,
        isFinal: Bool,
        at date: Date = .now
    ) {
        let text = Self.clean(fragment)
        guard !text.isEmpty else { return }

        if var current = pending[role] {
            current.text = Self.merge(current.text, text)
            current.endedAt = date
            pending[role] = current
        } else {
            pending[role] = Pending(text: text, startedAt: date, endedAt: date)
        }

        // The realtime provider marks turnComplete on its final content event. At
        // that point an earlier input fragment may not be repeated as final, so
        // commit every pending role in original arrival order.
        if isFinal { flushPending() }
    }

    public mutating func finish() -> [ConversationTurn] {
        flushPending()
        return finalized
    }

    public mutating func completeTurn() -> [ConversationTurn] {
        flushPending()
        return finalized
    }

    public var snapshot: [ConversationTurn] {
        finalized + pending
            .map { role, value in
                ConversationTurn(
                    role: role,
                    text: value.text,
                    startedAt: value.startedAt,
                    endedAt: value.endedAt
                )
            }
            .sorted { $0.startedAt < $1.startedAt }
    }

    private mutating func flushPending() {
        let turns = pending.map { role, value in
            ConversationTurn(
                role: role,
                text: value.text,
                startedAt: value.startedAt,
                endedAt: value.endedAt
            )
        }
        .sorted { lhs, rhs in
            if lhs.startedAt == rhs.startedAt { return lhs.role.rawValue > rhs.role.rawValue }
            return lhs.startedAt < rhs.startedAt
        }
        finalized.append(contentsOf: turns)
        pending.removeAll(keepingCapacity: true)
    }

    private static func clean(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\u{0000}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func merge(_ current: String, _ incoming: String) -> String {
        if current == incoming || current.hasSuffix(incoming) { return current }
        if incoming.hasPrefix(current) { return incoming }
        if current.hasPrefix(incoming) { return current }

        let maximumOverlap = min(current.count, incoming.count)
        if maximumOverlap > 0 {
            for length in stride(from: maximumOverlap, through: 1, by: -1) {
                if current.suffix(length) == incoming.prefix(length) {
                    return current + incoming.dropFirst(length)
                }
            }
        }
        let separator = current.last?.isASCII == true && incoming.first?.isASCII == true ? " " : ""
        return current + separator + incoming
    }
}
