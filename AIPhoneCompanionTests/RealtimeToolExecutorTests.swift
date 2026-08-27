import Foundation
import Testing
@testable import AIPhoneCompanionCore

struct RealtimeToolExecutorTests {
    @Test("Current-time function returns a deterministic requested time zone")
    func currentTime() throws {
        let response = RealtimeToolExecutor().execute(RealtimeToolCall(
            id: "call-1",
            name: RealtimeToolExecutor.currentLocalTimeName,
            arguments: ["timeZone": .string("Asia/Shanghai")]
        ), now: Date(timeIntervalSince1970: 0))

        #expect(response.callId == "call-1")
        #expect(response.response["ok"] == .bool(true))
        #expect(response.response["timeZone"] == .string("Asia/Shanghai"))
        guard case let .string(localTime) = response.response["localTime"] else {
            Issue.record("Missing local time")
            return
        }
        #expect(localTime.contains("08:00:00"))
    }

    @Test("Unknown tools and invalid time zones fail closed without side effects")
    func failsClosed() {
        let executor = RealtimeToolExecutor()
        let unknown = executor.execute(RealtimeToolCall(
            id: "unknown-1",
            name: "delete_everything",
            arguments: [:]
        ))
        #expect(unknown.response["ok"] == .bool(false))
        #expect(unknown.response["error"] == .string("unsupported_tool"))

        let invalid = executor.execute(RealtimeToolCall(
            id: "time-2",
            name: RealtimeToolExecutor.currentLocalTimeName,
            arguments: ["timeZone": .string("Not/A_TimeZone")]
        ))
        #expect(invalid.response["error"] == .string("invalid_time_zone"))

        for arguments: [String: RealtimeToolValue] in [
            [:],
            ["timeZone": .number(8)],
            ["timeZone": .string("   ")]
        ] {
            let malformed = executor.execute(RealtimeToolCall(
                id: "time-malformed",
                name: RealtimeToolExecutor.currentLocalTimeName,
                arguments: arguments
            ))
            #expect(malformed.response["ok"] == .bool(false))
            #expect(malformed.response["error"] == .string("invalid_arguments"))
        }
    }
}
