import Foundation
import Testing
@testable import AIPhoneCompanionCore

@MainActor
struct RelationshipEvolutionServiceTests {
    private func makeCompanion(id: UUID = UUID()) -> CompanionTA {
        CompanionTA(
            id: id,
            name: "志明",
            initial: "Z",
            avatarBackground: "#5B7CFA",
            virtualPhoneNumber: "13872815200",
            voiceId: "male-a",
            identityDescription: "一个认识很多年的朋友",
            relationshipState: "朋友"
        )
    }

    @Test("An explicitly mutual relationship proposal changes state and keeps history")
    func explicitAcceptedProposal() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let taRepository = SwiftDataTARepository(context: container.mainContext)
        let repository = SwiftDataRelationshipEventRepository(context: container.mainContext)
        let service = RelationshipEvolutionService(repository: repository)
        let ta = makeCompanion()
        try taRepository.save(ta)
        let callId = UUID()

        let outcome = try service.process(
            companion: ta,
            callId: callId,
            userUtterances: ["我们要不要在一起？"],
            companionUtterances: ["好啊，我愿意。"]
        )

        #expect(outcome == .relationshipChanged(from: "朋友", to: "恋人"))
        #expect(ta.relationshipState == "恋人")
        let history = try repository.fetchHistory(for: ta.id)
        #expect(history.count == 1)
        #expect(history[0].fromState == "朋友")
        #expect(history[0].toState == "恋人")
        #expect(history[0].sourceCallId == callId)
        #expect(try service.process(
            companion: ta,
            callId: callId,
            userUtterances: ["我们要不要在一起？"],
            companionUtterances: ["好啊，我愿意。"]
        ) == .alreadyProcessed)
    }

    @Test("TA rejection preserves the current relationship but records the key moment")
    func rejectionKeepsBoundary() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataRelationshipEventRepository(context: container.mainContext)
        let service = RelationshipEvolutionService(repository: repository)
        let ta = makeCompanion()

        let outcome = try service.process(
            companion: ta,
            callId: UUID(),
            userUtterances: ["我们在一起好不好？"],
            companionUtterances: ["我不想改变现在这样，还是做朋友吧。"]
        )

        #expect(outcome == .eventRecorded(type: "romanceRejected"))
        #expect(ta.relationshipState == "朋友")
        let event = try #require(repository.fetchHistory(for: ta.id).first)
        #expect(event.fromState == "朋友")
        #expect(event.toState == "朋友")
    }

    @Test("TA hesitation is recorded as deferred rather than rejected")
    func hesitationIsDeferred() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataRelationshipEventRepository(context: container.mainContext)
        let service = RelationshipEvolutionService(repository: repository)
        let ta = makeCompanion()

        let outcome = try service.process(
            companion: ta,
            callId: UUID(),
            userUtterances: ["我们要不要在一起？"],
            companionUtterances: ["对不起，我还没准备好，再给我一点时间。"]
        )

        #expect(outcome == .eventRecorded(type: "romanceDeferred"))
        #expect(ta.relationshipState == "朋友")
        let event = try #require(repository.fetchHistory(for: ta.id).first)
        #expect(event.summary.contains("慢一点"))
        #expect(event.fromState == event.toState)
    }

    @Test("A negative phrase containing 好 is never mistaken for acceptance")
    func negativeGoodPhraseIsRejected() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataRelationshipEventRepository(context: container.mainContext)
        let service = RelationshipEvolutionService(repository: repository)
        let ta = makeCompanion()

        let outcome = try service.process(
            companion: ta,
            callId: UUID(),
            userUtterances: ["那我们还是做朋友吧。"],
            companionUtterances: ["我觉得这样不太好，我们不适合做朋友。"]
        )

        #expect(outcome == .eventRecorded(type: "friendshipRejected"))
        #expect(ta.relationshipState == "朋友")
        #expect(try repository.fetchHistory(for: ta.id).count == 1)
    }

    @Test("Gradual affection requires three distinct calls before natural evolution")
    func gradualEvolution() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataRelationshipEventRepository(context: container.mainContext)
        let service = RelationshipEvolutionService(repository: repository)
        let ta = makeCompanion()

        for index in 0 ..< 2 {
            let outcome = try service.process(
                companion: ta,
                callId: UUID(),
                userUtterances: ["我觉得我好像挺喜欢你的。"],
                companionUtterances: ["我也越来越喜欢你了。"]
            )
            #expect(outcome == .eventRecorded(type: "mutualAffectionSignal"), "call \(index)")
            #expect(ta.relationshipState == "朋友")
        }

        let third = try service.process(
            companion: ta,
            callId: UUID(),
            userUtterances: ["你对我真的很重要。"],
            companionUtterances: ["你对我也很重要。"]
        )
        #expect(third == .relationshipChanged(from: "朋友", to: "暧昧"))
        #expect(ta.relationshipState == "暧昧")
        let history = try repository.fetchHistory(for: ta.id)
        #expect(history.count == 3)
        #expect(history.last?.type == "naturalEvolution")
        #expect(history.first?.toState == "朋友")
    }

    @Test("Affection without a reciprocal TA response never changes relationship")
    func noForcedAcceptance() throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let repository = SwiftDataRelationshipEventRepository(context: container.mainContext)
        let service = RelationshipEvolutionService(repository: repository)
        let ta = makeCompanion()

        let outcome = try service.process(
            companion: ta,
            callId: UUID(),
            userUtterances: ["我喜欢你。"],
            companionUtterances: ["嗯，我听到了。"]
        )
        #expect(outcome == .noCandidate)
        #expect(ta.relationshipState == "朋友")
        #expect(try repository.fetchHistory(for: ta.id).isEmpty)
    }
}
