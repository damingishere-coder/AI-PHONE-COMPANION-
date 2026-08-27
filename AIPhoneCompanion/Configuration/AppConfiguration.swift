import Foundation

public struct AppConfiguration: Equatable, Sendable {
    public let realtimeVoiceAPIKey: String?
    public let realtimeVoiceEphemeralToken: String?
    public let realtimeVoiceTokenBrokerURL: URL?
    public let realtimeVoiceModel: String
    public let realtimeVoiceSearchEnabled: Bool

    public init(
        realtimeVoiceAPIKey: String?,
        realtimeVoiceEphemeralToken: String? = nil,
        realtimeVoiceTokenBrokerURL: URL? = nil,
        realtimeVoiceModel: String = "gemini-3.1-flash-live-preview",
        realtimeVoiceSearchEnabled: Bool = true
    ) {
        let trimmedKey = realtimeVoiceAPIKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedToken = realtimeVoiceEphemeralToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.realtimeVoiceAPIKey = trimmedKey?.isEmpty == false ? trimmedKey : nil
        self.realtimeVoiceEphemeralToken = trimmedToken?.isEmpty == false ? trimmedToken : nil
        self.realtimeVoiceTokenBrokerURL = realtimeVoiceTokenBrokerURL
        self.realtimeVoiceModel = realtimeVoiceModel
        self.realtimeVoiceSearchEnabled = realtimeVoiceSearchEnabled
    }

    public static func fromEnvironment(
        _ environment: [String: String] = ProcessInfo.processInfo.environment,
        bundleValues: [String: Any] = Bundle.main.infoDictionary ?? [:]
    ) -> AppConfiguration {
        let bundledKey = bundleValues["GEMINI_API_KEY"] as? String
        let bundledToken = bundleValues["GEMINI_EPHEMERAL_TOKEN"] as? String
        let bundledBrokerURL = bundleValues["REALTIME_VOICE_TOKEN_BROKER_URL"] as? String
        let bundledModel = bundleValues["GEMINI_LIVE_MODEL"] as? String
        let bundledSearchEnabled = bundleValues["REALTIME_VOICE_SEARCH_ENABLED"]
        return AppConfiguration(
            realtimeVoiceAPIKey: nonBlank(environment["GEMINI_API_KEY"]) ?? bundledKey,
            realtimeVoiceEphemeralToken: nonBlank(environment["GEMINI_EPHEMERAL_TOKEN"])
                ?? bundledToken,
            realtimeVoiceTokenBrokerURL: URL(string:
                nonBlank(environment["REALTIME_VOICE_TOKEN_BROKER_URL"])
                    ?? nonBlank(bundledBrokerURL)
                    ?? ""
            ),
            realtimeVoiceModel: nonBlank(environment["GEMINI_LIVE_MODEL"])
                ?? nonBlank(bundledModel)
                ?? "gemini-3.1-flash-live-preview",
            realtimeVoiceSearchEnabled: boolean(
                environment["REALTIME_VOICE_SEARCH_ENABLED"]
            ) ?? boolean(bundledSearchEnabled) ?? true
        )
    }

    private static func nonBlank(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func boolean(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let value = value as? NSNumber { return value.boolValue }
        guard let value = value as? String else { return nil }
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes": return true
        case "0", "false", "no": return false
        default: return nil
        }
    }
}
