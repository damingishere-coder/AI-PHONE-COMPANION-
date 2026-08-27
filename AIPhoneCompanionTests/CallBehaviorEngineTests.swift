import Foundation
import Testing
@testable import AIPhoneCompanionCore

struct CallBehaviorEngineTests {
    private let start = Date(timeIntervalSince1970: 1_000)

    @Test("Ring count is deterministically constrained to one through three")
    func ringCountRange() {
        #expect(RingCountPicker.pick(source: 0) == 1)
        #expect(RingCountPicker.pick(source: 1) == 2)
        #expect(RingCountPicker.pick(source: 2) == 3)
        #expect(RingCountPicker.pick(source: 3) == 1)
        #expect((1 ... 3).contains(RingCountPicker.random()))
    }

    @Test("Ten seconds of silence requests one contextual nudge per user turn")
    func contextualNudge() {
        var engine = CallBehaviorEngine()
        engine.connected(at: start)

        #expect(engine.actions(at: start.addingTimeInterval(9.99)).isEmpty)
        #expect(engine.actions(at: start.addingTimeInterval(10)) == [.requestContextualNudge])
        #expect(engine.actions(at: start.addingTimeInterval(30)).isEmpty)

        engine.recordUserActivity(at: start.addingTimeInterval(31))
        #expect(engine.actions(at: start.addingTimeInterval(40.99)).isEmpty)
        #expect(engine.actions(at: start.addingTimeInterval(41)) == [.requestContextualNudge])
    }

    @Test("Companion audio resets silence without causing repeated nudges")
    func companionActivity() {
        var engine = CallBehaviorEngine()
        engine.connected(at: start)
        #expect(engine.actions(at: start.addingTimeInterval(10)) == [.requestContextualNudge])

        engine.recordCompanionActivity(at: start.addingTimeInterval(12))
        #expect(engine.actions(at: start.addingTimeInterval(22)).isEmpty)
        #expect(engine.actions(at: start.addingTimeInterval(192)) == [.requestNaturalGoodbye])
    }

    @Test("Three minutes of silence asks for a goodbye before ending")
    func naturalSilenceHangup() {
        var engine = CallBehaviorEngine()
        engine.connected(at: start)

        #expect(engine.actions(at: start.addingTimeInterval(180)) == [.requestNaturalGoodbye])
        #expect(engine.actions(at: start.addingTimeInterval(182.99)).isEmpty)
        #expect(engine.actions(at: start.addingTimeInterval(183)) == [.endAfterSilence])
        #expect(engine.actions(at: start.addingTimeInterval(184)).isEmpty)
    }

    @Test("A user interruption cancels a pending silence goodbye")
    func interruptionCancelsGoodbye() {
        var engine = CallBehaviorEngine()
        engine.connected(at: start)
        #expect(engine.actions(at: start.addingTimeInterval(180)) == [.requestNaturalGoodbye])

        engine.recordUserActivity(at: start.addingTimeInterval(181))
        #expect(engine.actions(at: start.addingTimeInterval(184)).isEmpty)
        #expect(engine.actions(at: start.addingTimeInterval(191)) == [.requestContextualNudge])
    }

    @Test("A call reaches the one-hour cap only after a natural goodbye window")
    func maximumDuration() {
        var engine = CallBehaviorEngine()
        engine.connected(at: start)
        engine.recordCompanionActivity(at: start.addingTimeInterval(3_599))

        #expect(engine.actions(at: start.addingTimeInterval(3_600)) == [
            .requestMaximumDurationGoodbye
        ])
        engine.recordUserActivity(at: start.addingTimeInterval(3_601))
        #expect(engine.actions(at: start.addingTimeInterval(3_602.99)).isEmpty)
        #expect(engine.actions(at: start.addingTimeInterval(3_603)) == [
            .endAtMaximumDuration
        ])
    }

    @Test("A virtual one-hour active call has no premature behavior termination")
    func virtualOneHourCall() {
        var engine = CallBehaviorEngine()
        engine.connected(at: start)

        for second in 1 ..< 3_600 {
            let date = start.addingTimeInterval(TimeInterval(second))
            if second.isMultiple(of: 4) { engine.recordCompanionActivity(at: date) }
            if second.isMultiple(of: 7) { engine.recordUserActivity(at: date) }
            #expect(engine.actions(at: date).isEmpty)
        }
        #expect(engine.actions(at: start.addingTimeInterval(3_600)) == [
            .requestMaximumDurationGoodbye
        ])
    }
}
