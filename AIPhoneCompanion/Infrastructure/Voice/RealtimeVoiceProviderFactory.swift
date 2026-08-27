import Foundation

@MainActor
public enum RealtimeVoiceProviderFactory {
    public static func make(configuration: AppConfiguration) -> any RealtimeVoiceProvider {
        GeminiLiveProvider(configuration: configuration)
    }
}
