@preconcurrency import AVFoundation
import Foundation

public protocol CallRingtoneService: Sendable {
    func play(ringCount: Int) async throws
    func stop() async
}

public protocol CallRingtoneServiceFactory: Sendable {
    func make() -> any CallRingtoneService
}

public struct DefaultCallRingtoneServiceFactory: CallRingtoneServiceFactory {
    public init() {}

    public func make() -> any CallRingtoneService {
        SynthesizedCallRingtoneService()
    }
}

/// Generates a local two-tone telephone ring, avoiding bundled copyrighted audio
/// and keeping session setup concurrent with the audible 1...3 ring cadence.
actor SynthesizedCallRingtoneService: CallRingtoneService {
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var stopped = false

    func play(ringCount: Int) async throws {
        let count = min(max(ringCount, 1), 3)
        stopped = false

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.duckOthers])
        try session.setActive(true)
        #endif

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        let buffer = Self.makeRingBuffer(format: format)
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        try engine.start()
        self.engine = engine
        self.player = player

        do {
            for index in 0 ..< count {
                try Task.checkCancellation()
                guard !stopped else { break }
                await player.scheduleBuffer(buffer)
                player.play()
                try await Task.sleep(for: .milliseconds(1_250))
                player.stop()
                player.reset()
                if index < count - 1 {
                    try await Task.sleep(for: .milliseconds(650))
                }
            }
            cleanup()
        } catch {
            cleanup()
            throw error
        }
    }

    func stop() async {
        stopped = true
        cleanup()
    }

    private func cleanup() {
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
        #endif
    }

    private static func makeRingBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer {
        let duration = 1.15
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)!
        buffer.frameLength = frameCount
        let samples = buffer.floatChannelData![0]
        let sampleRate = format.sampleRate
        let audibleDuration = 1.05

        for frame in 0 ..< Int(frameCount) {
            let time = Double(frame) / sampleRate
            guard time < audibleDuration else {
                samples[frame] = 0
                continue
            }
            let edge = min(
                min(time / 0.012, (audibleDuration - time) / 0.025),
                1
            )
            let tone = sin(2 * .pi * 440 * time) + sin(2 * .pi * 480 * time)
            samples[frame] = Float(0.16 * max(0, edge) * tone)
        }
        return buffer
    }
}
