import Foundation

public enum RealtimeAudioEvent: Equatable, Sendable {
    case interruptionBegan
    case recovered
    case routeChanged
    case failed(message: String)
}

public protocol RealtimeAudioService: Sendable {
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
