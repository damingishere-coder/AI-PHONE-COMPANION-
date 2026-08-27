import Foundation
import SwiftData

@Model
public final class CompanionTA {
    @Attribute(.unique) public var id: UUID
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
