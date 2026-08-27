import Testing
@testable import AIPhoneCompanionCore

struct DiagnosticsReportBuilderTests {
    @Test("Feedback diagnostics contain only coarse operational metadata")
    func privacySafeReport() {
        let report = DiagnosticsReportBuilder().build(DiagnosticsSnapshot(
            appVersion: "1.0",
            buildNumber: "7",
            systemVersion: "iOS 18\nInjected: secret",
            callCount: 3,
            totalReconnectCount: 1,
            failedCallCount: 1
        ))

        #expect(report.contains("Taya 反馈"))
        #expect(report.contains("App: 1.0 (7)"))
        #expect(report.contains("Calls: 3"))
        #expect(!report.contains("Transcript"))
        #expect(!report.contains("Memory:"))
        #expect(!report.contains("API Key"))
        #expect(!report.contains("\nInjected:"))
    }
}
