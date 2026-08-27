import Foundation

public struct DiagnosticsSnapshot: Equatable, Sendable {
    public let appVersion: String
    public let buildNumber: String
    public let systemVersion: String
    public let callCount: Int
    public let totalReconnectCount: Int
    public let failedCallCount: Int

    public init(
        appVersion: String,
        buildNumber: String,
        systemVersion: String,
        callCount: Int,
        totalReconnectCount: Int,
        failedCallCount: Int
    ) {
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.systemVersion = systemVersion
        self.callCount = max(0, callCount)
        self.totalReconnectCount = max(0, totalReconnectCount)
        self.failedCallCount = max(0, failedCallCount)
    }
}

public struct DiagnosticsReportBuilder: Sendable {
    public init() {}

    public func build(_ snapshot: DiagnosticsSnapshot) -> String {
        """
        Taya 反馈

        请在这里补充：发生了什么、你原本期待什么：

        --- 不含对话、记忆或密钥的诊断信息 ---
        App: \(clean(snapshot.appVersion)) (\(clean(snapshot.buildNumber)))
        System: \(clean(snapshot.systemVersion))
        Calls: \(snapshot.callCount)
        Reconnects: \(snapshot.totalReconnectCount)
        Failed calls: \(snapshot.failedCallCount)
        """
    }

    private func clean(_ value: String) -> String {
        value.components(separatedBy: .newlines).joined(separator: " ")
    }
}
