import Foundation
import Testing
@testable import AIPhoneCompanionCore

struct CallSessionStateMachineTests {
    @Test("A fake call produces a persisted-compatible record on hangup")
    func completesCall() throws {
        let taId = UUID()
        let start = Date(timeIntervalSince1970: 1_000)
        var session = CallSessionStateMachine(taId: taId)

        session.start(at: start)
        #expect(session.phase == .ringing)
        session.connect(at: start.addingTimeInterval(2))
        #expect(session.phase == .connected)
        #expect(session.elapsed(at: start.addingTimeInterval(12)) == 10)

        let outcome = session.end(
            reason: .userEnded,
            at: start.addingTimeInterval(12)
        )
        let record = try #require(outcome)
        #expect(record.taId == taId)
        #expect(record.duration == 10)
        #expect(record.endReason == .userEnded)
        #expect(session.isEnded)
    }

    @Test("Mute and speaker only change after connection")
    func togglesControls() {
        var session = CallSessionStateMachine(taId: UUID())
        session.toggleMute()
        #expect(!session.isMuted)
        session.start()
        session.connect()
        session.toggleMute()
        session.toggleSpeaker()
        #expect(session.isMuted)
        #expect(session.isSpeakerEnabled)
    }

    @Test("Ending is idempotent")
    func endsOnlyOnce() {
        var session = CallSessionStateMachine(taId: UUID())
        session.start()
        #expect(session.end(reason: .userEnded) != nil)
        #expect(session.end(reason: .userEnded) == nil)
    }

    @Test("Successful reconnects are retained in the call record")
    func recordsReconnects() throws {
        var session = CallSessionStateMachine(taId: UUID())
        session.start()
        session.recordSuccessfulReconnect()
        #expect(session.reconnectCount == 0)

        session.connect()
        session.recordSuccessfulReconnect()
        session.recordSuccessfulReconnect()
        let outcome = session.end(reason: .networkFailure)
        let record = try #require(outcome)
        #expect(record.reconnectCount == 2)
    }
}
