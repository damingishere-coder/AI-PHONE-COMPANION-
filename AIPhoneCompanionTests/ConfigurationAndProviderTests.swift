import Foundation
import Testing
@testable import AIPhoneCompanionCore

struct ConfigurationAndProviderTests {
    @Test("Configuration reads secrets only from injected environment")
    func readsEnvironment() {
        let configuration = AppConfiguration.fromEnvironment([
            "GEMINI_API_KEY": "test-only-key",
            "GEMINI_EPHEMERAL_TOKEN": "short-lived-test-token",
            "REALTIME_VOICE_TOKEN_BROKER_URL": "https://tokens.example.test/realtime",
            "GEMINI_LIVE_MODEL": "test-model",
            "REALTIME_VOICE_SEARCH_ENABLED": "NO"
        ])

        #expect(configuration.realtimeVoiceAPIKey == "test-only-key")
        #expect(configuration.realtimeVoiceEphemeralToken == "short-lived-test-token")
        #expect(configuration.realtimeVoiceTokenBrokerURL?.absoluteString
            == "https://tokens.example.test/realtime")
        #expect(configuration.realtimeVoiceModel == "test-model")
        #expect(configuration.realtimeVoiceSearchEnabled == false)
    }

    @Test("Search stays enabled unless an explicit local override disables it")
    func searchDefaultsAndOverrides() {
        #expect(AppConfiguration(realtimeVoiceAPIKey: nil).realtimeVoiceSearchEnabled)
        #expect(AppConfiguration.fromEnvironment(
            [:],
            bundleValues: ["REALTIME_VOICE_SEARCH_ENABLED": false]
        ).realtimeVoiceSearchEnabled == false)
        #expect(AppConfiguration.fromEnvironment([
            "REALTIME_VOICE_SEARCH_ENABLED": "YES"
        ]).realtimeVoiceSearchEnabled)
    }

    @Test("Blank ephemeral tokens are treated as missing")
    func rejectsBlankToken() {
        let configuration = AppConfiguration(
            realtimeVoiceAPIKey: nil,
            realtimeVoiceEphemeralToken: "  "
        )
        #expect(configuration.realtimeVoiceEphemeralToken == nil)
    }

    @Test("Blank API keys are treated as missing")
    func rejectsBlankKey() {
        let configuration = AppConfiguration(realtimeVoiceAPIKey: "  ")
        #expect(configuration.realtimeVoiceAPIKey == nil)
    }

    @Test("A local untracked developer build setting can provide a key")
    func readsBundledBuildSetting() {
        let configuration = AppConfiguration.fromEnvironment(
            [:],
            bundleValues: ["GEMINI_API_KEY": "local-build-key"]
        )
        #expect(configuration.realtimeVoiceAPIKey == "local-build-key")
    }

    @Test("Blank scheme variables do not shadow secure bundled developer settings")
    func blankEnvironmentFallsBackToBundle() {
        let configuration = AppConfiguration.fromEnvironment(
            [
                "GEMINI_API_KEY": "  ",
                "GEMINI_EPHEMERAL_TOKEN": "",
                "GEMINI_LIVE_MODEL": " "
            ],
            bundleValues: [
                "GEMINI_API_KEY": "local-build-key",
                "GEMINI_EPHEMERAL_TOKEN": "fresh-token",
                "GEMINI_LIVE_MODEL": "gemini-3.1-flash-live-preview"
            ]
        )

        #expect(configuration.realtimeVoiceAPIKey == "local-build-key")
        #expect(configuration.realtimeVoiceEphemeralToken == "fresh-token")
        #expect(configuration.realtimeVoiceModel == "gemini-3.1-flash-live-preview")
    }

    @Test("Gemini remains behind the provider protocol")
    @MainActor
    func providerBoundary() async {
        let provider: any RealtimeVoiceProvider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: nil)
        )
        let session = RealtimeSessionConfiguration(
            systemInstruction: "这是一通电话。",
            voiceId: "male-a",
            model: "gemini-3.1-flash-live-preview"
        )

        do {
            try await provider.prepare(configuration: session)
            Issue.record("Expected missing key error")
        } catch let error as AppError {
            #expect(error == .configuration(.missingRealtimeVoiceAPIKey))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
