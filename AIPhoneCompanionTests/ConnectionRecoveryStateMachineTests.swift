import Foundation
import Testing
@testable import AIPhoneCompanionCore

struct ConnectionRecoveryStateMachineTests {
    @Test("Recovery retries inside ten seconds and gives up at the deadline")
    func tenSecondWindow() {
        let start = Date(timeIntervalSince1970: 5_000)
        var recovery = ConnectionRecoveryStateMachine(startedAt: start)

        #expect(recovery.nextDecision(at: start) == .attempt(number: 1))
        #expect(recovery.nextDecision(at: start.addingTimeInterval(0.5)) == .wait(0.5))
        #expect(recovery.nextDecision(at: start.addingTimeInterval(1)) == .attempt(number: 2))
        #expect(recovery.nextDecision(at: start.addingTimeInterval(9.9)) == .attempt(number: 3))
        #expect(recovery.nextDecision(at: start.addingTimeInterval(10)) == .giveUp)
        #expect(recovery.attemptCount == 3)
    }
}
