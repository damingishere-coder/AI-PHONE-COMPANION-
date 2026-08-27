#if !SWIFT_PACKAGE
@preconcurrency import AVFoundation
import Foundation
import Testing
@testable import AIPhoneCompanionCore

@MainActor
private final class ControllerMockProvider: RealtimeVoiceProvider {
    let events: AsyncStream<RealtimeVoiceEvent>
    private let eventContinuation: AsyncStream<RealtimeVoiceEvent>.Continuation

    var blocksConnection = false
    var prepareError: AppError?
    private(set) var preparedConfigurations: [RealtimeSessionConfiguration] = []
    private(set) var connectTokens: [String?] = []
    private(set) var contextUpdates: [String] = []
    private(set) var audioFrames: [AudioFrame] = []
    private(set) var toolResponses: [RealtimeToolResponse] = []
    private(set) var disconnectCount = 0
    private var connectionContinuation: CheckedContinuation<Void, Never>?

    init() {
        var captured: AsyncStream<RealtimeVoiceEvent>.Continuation?
        events = AsyncStream(bufferingPolicy: .bufferingNewest(64)) { captured = $0 }
        eventContinuation = captured!
    }

    func prepare(configuration: RealtimeSessionConfiguration) async throws {
        if let prepareError { throw prepareError }
        preparedConfigurations.append(configuration)
    }

    func connect(resumeToken: String?) async throws {
        connectTokens.append(resumeToken)
        if blocksConnection {
            await withCheckedContinuation { continuation in
                connectionContinuation = continuation
            }
        }
    }

    func send(audioFrame: AudioFrame) async throws { audioFrames.append(audioFrame) }
    func send(contextUpdate: String) async throws { contextUpdates.append(contextUpdate) }
    func send(toolResponse: RealtimeToolResponse) async throws { toolResponses.append(toolResponse) }
    func interrupt() async {}
    func disconnect() async { disconnectCount += 1 }

    func releaseConnection() {
        blocksConnection = false
        connectionContinuation?.resume()
        connectionContinuation = nil
    }

    func emit(_ event: RealtimeVoiceEvent) { eventContinuation.yield(event) }
}

private actor ControllerMockAudioService: RealtimeAudioService {
    nonisolated let microphoneFrames: AsyncStream<AudioFrame>
    nonisolated let events: AsyncStream<RealtimeAudioEvent>
    private let microphoneContinuation: AsyncStream<AudioFrame>.Continuation
    private let eventContinuation: AsyncStream<RealtimeAudioEvent>.Continuation

    private(set) var permissionRequestCount = 0
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private(set) var playbackFrames: [AudioFrame] = []
    private(set) var playbackInterruptCount = 0
    private(set) var mutedValues: [Bool] = []
    private(set) var speakerValues: [Bool] = []

    init() {
        var capturedMicrophone: AsyncStream<AudioFrame>.Continuation?
        microphoneFrames = AsyncStream(bufferingPolicy: .bufferingNewest(8)) {
            capturedMicrophone = $0
        }
        microphoneContinuation = capturedMicrophone!
        var capturedEvents: AsyncStream<RealtimeAudioEvent>.Continuation?
        events = AsyncStream(bufferingPolicy: .bufferingNewest(16)) {
            capturedEvents = $0
        }
        eventContinuation = capturedEvents!
    }

    func requestMicrophonePermission() async throws { permissionRequestCount += 1 }
    func start() async throws { startCount += 1 }
    func enqueueForPlayback(_ frame: AudioFrame) async throws { playbackFrames.append(frame) }
    func interruptPlayback() async { playbackInterruptCount += 1 }
    func setMuted(_ muted: Bool) async { mutedValues.append(muted) }
    func setSpeakerEnabled(_ enabled: Bool) async throws { speakerValues.append(enabled) }
    func stop() async { stopCount += 1 }

    func emitMicrophone(_ frame: AudioFrame) { microphoneContinuation.yield(frame) }
    func emit(_ event: RealtimeAudioEvent) { eventContinuation.yield(event) }
}

private actor ControllerMockRingtoneService: CallRingtoneService {
    private(set) var playedRingCounts: [Int] = []
    private(set) var stopCount = 0

    func play(ringCount: Int) async throws { playedRingCounts.append(ringCount) }
    func stop() async { stopCount += 1 }
}

@MainActor
struct LiveCallControllerTests {
    private func companion() -> CompanionTA {
        CompanionTA(
            name: "志明",
            initial: "Z",
            avatarBackground: "#5B7CFA",
            virtualPhoneNumber: "13872815200",
            voiceId: CuratedVoice.maleA.rawValue,
            identityDescription: "认识多年的朋友",
            relationshipState: "朋友"
        )
    }

    private func makeController(
        provider: ControllerMockProvider,
        audio: ControllerMockAudioService,
        ringtone: ControllerMockRingtoneService,
        ringCount: Int = 2,
        searchEnabled: Bool = true
    ) -> LiveCallController {
        LiveCallController(
            companion: companion(),
            configuration: AppConfiguration(
                realtimeVoiceAPIKey: "test-only-key",
                realtimeVoiceSearchEnabled: searchEnabled
            ),
            provider: provider,
            audioService: audio,
            ringtoneService: ringtone,
            ringCount: ringCount
        )
    }

    @Test("The app environment owns the platform audio factory and capabilities")
    func environmentOwnsPlatformFactories() async throws {
        let modelContainer = try PersistenceController.makeContainer(inMemory: true)
        let environment = TayaAppEnvironment(
            modelContainer: modelContainer,
            configuration: AppConfiguration(realtimeVoiceAPIKey: nil)
        )

        #expect(environment.audioCapabilities == .currentPlatform)
        let audioService = try environment.makeAudioService()
        #expect(audioService.capabilities == environment.audioCapabilities)
        await environment.makeRingtoneService().stop()
        #if os(macOS)
        #expect(environment.audioCapabilities.contains(.microphone))
        #expect(!environment.audioCapabilities.contains(.speakerOverride))
        #endif
    }

    @Test("A missing platform audio service ends fail-closed with a durable failure record")
    func missingAudioServiceFailsClosed() async throws {
        let provider = ControllerMockProvider()
        let ringtone = ControllerMockRingtoneService()
        let testCompanion = companion()
        let controller = LiveCallController(
            companion: testCompanion,
            configuration: AppConfiguration(realtimeVoiceAPIKey: "test-only-key"),
            provider: provider,
            audioService: nil,
            ringtoneService: ringtone,
            ringCount: 1
        )

        await controller.start(relationshipHistory: [], memoryContext: emptyMemoryContext())

        #expect(controller.requestedEndReason == .audioFailure)
        let record = try #require(await controller.end(reason: .audioFailure))
        #expect(record.endReason == .audioFailure)
        #expect(record.taId == testCompanion.id)
        #expect(provider.connectTokens.isEmpty)
    }

    @Test("A local Search override keeps Function Calling while omitting built-in Search")
    func searchCanBeDisabledForExternalQuotaIsolation() async {
        let provider = ControllerMockProvider()
        let audio = ControllerMockAudioService()
        let ringtone = ControllerMockRingtoneService()
        let controller = makeController(
            provider: provider,
            audio: audio,
            ringtone: ringtone,
            searchEnabled: false
        )

        await controller.start(relationshipHistory: [], memoryContext: emptyMemoryContext())

        #expect(provider.preparedConfigurations.first?.builtInTools.isEmpty == true)
        #expect(provider.preparedConfigurations.first?.functionTools
            == RealtimeToolExecutor.v1FunctionDefinitions)
        _ = await controller.end()
    }

    private func emptyMemoryContext() -> RetrievedMemoryContext {
        RetrievedMemoryContext(memories: [], futureEvents: [])
    }

    private func eventually(
        _ condition: @escaping @MainActor () async -> Bool
    ) async -> Bool {
        for _ in 0 ..< 100 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    @Test("Ringing and Live setup overlap, then audio starts and the first greeting is requested")
    func startOrchestration() async throws {
        let provider = ControllerMockProvider()
        provider.blocksConnection = true
        let audio = ControllerMockAudioService()
        let ringtone = ControllerMockRingtoneService()
        let controller = makeController(provider: provider, audio: audio, ringtone: ringtone)

        let startTask = Task {
            await controller.start(relationshipHistory: [], memoryContext: emptyMemoryContext())
        }
        #expect(await eventually {
            let rings = await ringtone.playedRingCounts
            return provider.connectTokens.count == 1 && rings == [2]
        })
        #expect(controller.session.phase == .ringing)

        provider.releaseConnection()
        await startTask.value

        #expect(controller.session.phase == .connected)
        #expect(await audio.permissionRequestCount == 1)
        #expect(await audio.startCount == 1)
        #expect(provider.preparedConfigurations.first?.builtInTools == [.webSearch])
        #expect(provider.contextUpdates.last?.contains("喂？") == true)
        _ = await controller.end()
    }

    @Test("Provider and audio events route through interruption handling into a persisted-compatible record")
    func eventRoutingAndRecord() async throws {
        let provider = ControllerMockProvider()
        let audio = ControllerMockAudioService()
        let ringtone = ControllerMockRingtoneService()
        let controller = makeController(provider: provider, audio: audio, ringtone: ringtone)
        await controller.start(relationshipHistory: [], memoryContext: emptyMemoryContext())
        let frame = AudioFrame(pcmData: Data([1, 2, 3, 4]), sampleRate: 24_000, channelCount: 1)

        provider.emit(.audio(frame))
        provider.emit(.interrupted)
        provider.emit(.inputTranscript("我明天去面试。", isFinal: true))
        provider.emit(.outputTranscript("我记住了。", isFinal: true))
        provider.emit(.turnComplete)
        #expect(await eventually {
            await audio.playbackInterruptCount == 1 && controller.transcriptTurns.count == 2
        })
        #expect(await audio.playbackFrames == [frame])

        await audio.emit(.failed(message: "interruption-not-resumable"))
        #expect(await eventually { controller.requestedEndReason == .audioFailure })
        let record = try #require(await controller.end(reason: .audioFailure))
        #expect(record.endReason == .audioFailure)
        #expect(record.taId == controller.session.taId)
        #expect(controller.transcript(for: record).turns.count == 2)
    }

    @Test("A recoverable disconnect reconnects with the latest Session Resumption handle")
    func recoveryUsesLatestHandle() async throws {
        let provider = ControllerMockProvider()
        let audio = ControllerMockAudioService()
        let ringtone = ControllerMockRingtoneService()
        let controller = makeController(provider: provider, audio: audio, ringtone: ringtone)
        await controller.start(relationshipHistory: [], memoryContext: emptyMemoryContext())

        provider.emit(.sessionResumeToken("latest-handle"))
        provider.emit(.disconnected(recoverable: true))
        #expect(await eventually {
            provider.connectTokens.count == 2 && controller.session.reconnectCount == 1
        })
        #expect(provider.connectTokens[1] == "latest-handle")
        _ = await controller.end()
    }

    @Test("A missing realtime credential fails safely before ringtone or audio startup")
    func preparationFailure() async {
        let provider = ControllerMockProvider()
        provider.prepareError = .configuration(.missingRealtimeVoiceAPIKey)
        let audio = ControllerMockAudioService()
        let ringtone = ControllerMockRingtoneService()
        let controller = makeController(provider: provider, audio: audio, ringtone: ringtone)

        await controller.start(relationshipHistory: [], memoryContext: emptyMemoryContext())

        #expect(controller.errorMessage != nil)
        #expect(await ringtone.playedRingCounts.isEmpty)
        #expect(await audio.startCount == 0)
        #expect(provider.disconnectCount == 1)
        #expect(await audio.stopCount == 1)
        await controller.cancelWithoutSaving()
    }

    #if os(iOS)
    @Test("An interruption that iOS forbids resuming emits a terminal audio failure")
    func nonResumableSystemInterruption() async throws {
        let service = try AVRealtimeAudioService()
        let nextEvent = Task { () -> RealtimeAudioEvent? in
            var iterator = service.events.makeAsyncIterator()
            return await iterator.next()
        }

        await service.handleInterruption(
            type: AVAudioSession.InterruptionType.ended.rawValue,
            options: nil
        )

        #expect(await nextEvent.value == .failed(message: "系统音频中断后无法恢复。"))
        await service.stop()
    }
    #endif
}
#endif
