import Foundation

public struct RealtimeAudioCapabilities: OptionSet, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let microphone = Self(rawValue: 1 << 0)
    public static let duplex = Self(rawValue: 1 << 1)
    public static let voiceProcessing = Self(rawValue: 1 << 2)
    public static let speakerOverride = Self(rawValue: 1 << 3)
    public static let bluetoothRouting = Self(rawValue: 1 << 4)
    public static let backgroundAudio = Self(rawValue: 1 << 5)
    public static let interruptionRecovery = Self(rawValue: 1 << 6)

    public static var currentPlatform: Self {
        #if os(iOS)
        [
            .microphone,
            .duplex,
            .voiceProcessing,
            .speakerOverride,
            .bluetoothRouting,
            .backgroundAudio,
            .interruptionRecovery,
        ]
        #elseif os(macOS)
        [.microphone, .duplex, .voiceProcessing, .interruptionRecovery]
        #else
        [.microphone, .duplex]
        #endif
    }
}

public enum RealtimeAudioEvent: Equatable, Sendable {
    case interruptionBegan
    case recovered
    case routeChanged
    case failed(message: String)
}

public protocol RealtimeAudioService: Sendable {
    var capabilities: RealtimeAudioCapabilities { get }
    var microphoneFrames: AsyncStream<AudioFrame> { get }
    var events: AsyncStream<RealtimeAudioEvent> { get }

    func requestMicrophonePermission() async throws
    func start() async throws
    func enqueueForPlayback(_ frame: AudioFrame) async throws
    func interruptPlayback() async
    func setMuted(_ muted: Bool) async
    func setSpeakerEnabled(_ enabled: Bool) async throws
    func stop() async
}

public extension RealtimeAudioService {
    var capabilities: RealtimeAudioCapabilities { .currentPlatform }
}

public protocol RealtimeAudioServiceFactory: Sendable {
    var capabilities: RealtimeAudioCapabilities { get }
    func make() throws -> any RealtimeAudioService
}

public struct DefaultRealtimeAudioServiceFactory: RealtimeAudioServiceFactory {
    public init() {}

    public var capabilities: RealtimeAudioCapabilities { .currentPlatform }

    public func make() throws -> any RealtimeAudioService {
        try AVRealtimeAudioService()
    }
}
