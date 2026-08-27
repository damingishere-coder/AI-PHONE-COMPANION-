import Foundation
import Testing
@testable import AIPhoneCompanionCore

private struct FixedAssetGenerator: TAAssetGenerating {
    func generate(for name: String) -> TAIdentityAssets {
        TAIdentityAssets(
            initial: DefaultTAAssetGenerator.initial(for: name),
            avatarBackground: "#5B7CFA",
            virtualPhoneNumber: "13872815200"
        )
    }
}

@MainActor
struct TAOnboardingServiceTests {
    @Test("Onboarding offers three curated identities and relationships")
    func offersCuratedChoices() {
        #expect(TAOnboardingPresets.identities.count == 3)
        #expect(TAOnboardingPresets.relationships.count == 3)
        #expect(TAOnboardingPresets.identities.map(\.value) == [
            "一个认识很多年的朋友",
            "一个一直喜欢但没有在一起的人",
            "一个温柔、懂我、也敢说真话的人",
        ])
        #expect(TAOnboardingPresets.relationships.map(\.value) == [
            "朋友", "很好的朋友", "暧昧",
        ])
    }

    @Test("Curated voices preserve old IDs and add the soft voice")
    func preservesVoiceCompatibility() {
        #expect(CuratedVoice.allCases.map(\.rawValue) == [
            "male-a", "female-a", "soft-a",
        ])
    }

    @Test("Initial generator supports Latin and Chinese names", arguments: [
        ("Ben", "B"),
        ("志明", "Z"),
        ("  alice", "A")
    ])
    func generatesInitial(input: (String, String)) {
        #expect(DefaultTAAssetGenerator.initial(for: input.0) == input.1)
    }

    @Test("The four answers create exactly the requested fixed TA")
    func createsTA() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataTARepository(context: container.mainContext)
        let service = TAOnboardingService(
            repository: repository,
            assetGenerator: FixedAssetGenerator()
        )

        let companion = try service.createTA(from: CreateTARequest(
            identityDescription: " 一个认识很多年的朋友 ",
            name: " 志明 ",
            relationshipState: " 朋友 ",
            voice: .maleA
        ))

        #expect(companion.name == "志明")
        #expect(companion.initial == "Z")
        #expect(companion.avatarBackground == "#5B7CFA")
        #expect(companion.virtualPhoneNumber == "13872815200")
        #expect(companion.voiceId == CuratedVoice.maleA.rawValue)
        #expect(companion.identityDescription == "一个认识很多年的朋友")
        #expect(companion.relationshipState == "朋友")
        #expect(try repository.fetchActive()?.id == companion.id)
    }

    @Test("V1 rejects a second active TA")
    func rejectsSecondTA() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataTARepository(context: container.mainContext)
        let service = TAOnboardingService(
            repository: repository,
            assetGenerator: FixedAssetGenerator()
        )
        let first = CreateTARequest(
            identityDescription: "老朋友",
            name: "志明",
            relationshipState: "朋友",
            voice: .maleA
        )
        try service.createTA(from: first)

        #expect(throws: TAOnboardingError.companionAlreadyExists) {
            try service.createTA(from: CreateTARequest(
                identityDescription: "另一个人",
                name: "Ben",
                relationshipState: "朋友",
                voice: .femaleA
            ))
        }
        #expect(try repository.fetchAll().count == 1)
    }

    @Test("Required answers cannot be blank")
    func validatesAnswers() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataTARepository(context: container.mainContext)
        let service = TAOnboardingService(repository: repository)

        #expect(throws: TAOnboardingError.missingIdentity) {
            try service.createTA(from: CreateTARequest(
                identityDescription: " ", name: "志明",
                relationshipState: "朋友", voice: .maleA
            ))
        }
    }
}
