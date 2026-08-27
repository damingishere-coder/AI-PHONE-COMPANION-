import Foundation

@MainActor
public protocol RealtimeVoiceProviderMaking {
    func make(configuration: AppConfiguration) -> any RealtimeVoiceProvider
}

@MainActor
public struct DefaultRealtimeVoiceProviderFactory: RealtimeVoiceProviderMaking {
    public init() {}

    public func make(configuration: AppConfiguration) -> any RealtimeVoiceProvider {
        GeminiLiveProvider(configuration: configuration)
    }
}

@MainActor
public enum RealtimeVoiceProviderFactory {
    public static func make(configuration: AppConfiguration) -> any RealtimeVoiceProvider {
        DefaultRealtimeVoiceProviderFactory().make(configuration: configuration)
    }
}
