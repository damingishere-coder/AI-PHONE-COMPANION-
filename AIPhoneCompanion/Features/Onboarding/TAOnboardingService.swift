import Foundation

public enum CuratedVoice: String, CaseIterable, Identifiable, Sendable {
    case maleA = "male-a"
    case femaleA = "female-a"
    case softA = "soft-a"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .maleA: "沉稳"
        case .femaleA: "清晰"
        case .softA: "温柔"
        }
    }

    public var description: String {
        switch self {
        case .maleA: "稳重自然，适合慢慢聊"
        case .femaleA: "清澈利落，表达更直接"
        case .softA: "柔和安静，陪伴感更强"
        }
    }
}

struct TAOnboardingChoice: Equatable, Identifiable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let value: String
    let systemName: String
}

enum TAOnboardingPresets {
    static let identities = [
        TAOnboardingChoice(
            id: "old-friend",
            title: "老朋友",
            subtitle: "认识很久，什么都能自然地聊",
            value: "一个认识很多年的朋友",
            systemName: "clock.arrow.circlepath"
        ),
        TAOnboardingChoice(
            id: "unspoken-love",
            title: "心动的人",
            subtitle: "一直喜欢，只是还没有在一起",
            value: "一个一直喜欢但没有在一起的人",
            systemName: "heart"
        ),
        TAOnboardingChoice(
            id: "understanding-companion",
            title: "懂你的陪伴者",
            subtitle: "温柔、懂你，也愿意说真话",
            value: "一个温柔、懂我、也敢说真话的人",
            systemName: "sparkles"
        ),
    ]

    static let relationships = [
        TAOnboardingChoice(
            id: "friend",
            title: "朋友",
            subtitle: "轻松自然，像平常一样相处",
            value: "朋友",
            systemName: "person.2"
        ),
        TAOnboardingChoice(
            id: "close-friend",
            title: "很亲近",
            subtitle: "彼此熟悉，也愿意分享心事",
            value: "很好的朋友",
            systemName: "person.2.fill"
        ),
        TAOnboardingChoice(
            id: "getting-closer",
            title: "正在靠近",
            subtitle: "有些暧昧，也有一些期待",
            value: "暧昧",
            systemName: "heart.fill"
        ),
    ]
}

public struct CreateTARequest: Equatable, Sendable {
    public let identityDescription: String
    public let name: String
    public let relationshipState: String
    public let voice: CuratedVoice

    public init(
        identityDescription: String,
        name: String,
        relationshipState: String,
        voice: CuratedVoice
    ) {
        self.identityDescription = identityDescription
        self.name = name
        self.relationshipState = relationshipState
        self.voice = voice
    }
}

public struct TAIdentityAssets: Equatable, Sendable {
    public let initial: String
    public let avatarBackground: String
    public let virtualPhoneNumber: String

    public init(initial: String, avatarBackground: String, virtualPhoneNumber: String) {
        self.initial = initial
        self.avatarBackground = avatarBackground
        self.virtualPhoneNumber = virtualPhoneNumber
    }
}

public protocol TAAssetGenerating {
    func generate(for name: String) -> TAIdentityAssets
}

public struct DefaultTAAssetGenerator: TAAssetGenerating, Sendable {
    public static let avatarPalette = [
        "#5B7CFA", "#00A88F", "#E46A76", "#9B6BE8",
        "#E59332", "#4C8DAE", "#D65CA8", "#65747F"
    ]

    public init() {}

    public func generate(for name: String) -> TAIdentityAssets {
        var random = SystemRandomNumberGenerator()
        let color = Self.avatarPalette.randomElement(using: &random)
            ?? Self.avatarPalette[0]
        let prefix = [130, 131, 132, 133, 135, 136, 137, 138, 139]
            .randomElement(using: &random) ?? 138
        let suffix = (0..<8).map { _ in String(Int.random(in: 0...9, using: &random)) }
            .joined()

        return TAIdentityAssets(
            initial: Self.initial(for: name),
            avatarBackground: color,
            virtualPhoneNumber: "\(prefix)\(suffix)"
        )
    }

    public static func initial(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "?" }

        let latin = trimmed
            .applyingTransform(.mandarinToLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false)
        let candidate = latin?
            .first(where: { $0.isLetter || $0.isNumber })
            ?? trimmed.first
        return candidate.map { String($0).uppercased() } ?? "?"
    }
}

public enum TAOnboardingError: LocalizedError, Equatable, Sendable {
    case missingIdentity
    case missingName
    case missingRelationship
    case companionAlreadyExists

    public var errorDescription: String? {
        switch self {
        case .missingIdentity: "先说说 TA 是谁。"
        case .missingName: "给 TA 起个名字。"
        case .missingRelationship: "说说你们现在是什么关系。"
        case .companionAlreadyExists: "V1 只能拥有一个固定 TA。"
        }
    }
}

@MainActor
public final class TAOnboardingService {
    private let repository: any TARepository
    private let assetGenerator: any TAAssetGenerating

    public init(
        repository: any TARepository,
        assetGenerator: any TAAssetGenerating = DefaultTAAssetGenerator()
    ) {
        self.repository = repository
        self.assetGenerator = assetGenerator
    }

    @discardableResult
    public func createTA(from request: CreateTARequest) throws -> CompanionTA {
        let identity = request.identityDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = request.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let relationship = request.relationshipState.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !identity.isEmpty else { throw TAOnboardingError.missingIdentity }
        guard !name.isEmpty else { throw TAOnboardingError.missingName }
        guard !relationship.isEmpty else { throw TAOnboardingError.missingRelationship }
        guard try repository.fetchActive() == nil else {
            throw TAOnboardingError.companionAlreadyExists
        }

        let assets = assetGenerator.generate(for: name)
        let companion = CompanionTA(
            name: name,
            initial: assets.initial,
            avatarBackground: assets.avatarBackground,
            virtualPhoneNumber: assets.virtualPhoneNumber,
            voiceId: request.voice.rawValue,
            identityDescription: identity,
            relationshipState: relationship
        )
        try repository.save(companion)
        return companion
    }
}
