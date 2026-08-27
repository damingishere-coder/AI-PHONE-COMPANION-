@preconcurrency import AVFoundation
import Foundation

actor AVRealtimeAudioService: RealtimeAudioService {
    nonisolated let capabilities = RealtimeAudioCapabilities.currentPlatform
    nonisolated let microphoneFrames: AsyncStream<AudioFrame>
    nonisolated let events: AsyncStream<RealtimeAudioEvent>
    private let frameContinuation: AsyncStream<AudioFrame>.Continuation
    private let eventContinuation: AsyncStream<RealtimeAudioEvent>.Continuation

    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var playbackConverter: AVAudioConverter?
    private var inputConverter: AVAudioConverter?
    private var isRunning = false
    private var isRecovering = false
    private var lifecycleGeneration = 0
    private var playbackQueue = BoundedAudioFrameQueue(capacity: 64)
    private var scheduledPlaybackBufferCount = 0
    private var playbackGeneration = 0
    private var notificationObservers: [NSObjectProtocol] = []

    private let modelInputFormat: AVAudioFormat
    private let modelOutputFormat: AVAudioFormat

    init() throws {
        guard let input = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: false
        ), let output = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 24_000,
            channels: 1,
            interleaved: true
        ) else {
            throw AppError.audio(.invalidFormat)
        }
        modelInputFormat = input
        modelOutputFormat = output
        var captured: AsyncStream<AudioFrame>.Continuation?
        microphoneFrames = AsyncStream(bufferingPolicy: .bufferingNewest(8)) {
            captured = $0
        }
        frameContinuation = captured!
        var capturedEvents: AsyncStream<RealtimeAudioEvent>.Continuation?
        events = AsyncStream(bufferingPolicy: .bufferingNewest(16)) {
            capturedEvents = $0
        }
        eventContinuation = capturedEvents!
    }

    deinit {
        frameContinuation.finish()
        eventContinuation.finish()
    }

    func requestMicrophonePermission() async throws {
        #if os(iOS)
        guard await AVAudioApplication.requestRecordPermission() else {
            throw AppError.audio(.microphonePermissionDenied)
        }
        #elseif os(macOS)
        let granted: Bool
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            granted = true
        case .notDetermined:
            granted = await AVCaptureDevice.requestAccess(for: .audio)
        case .denied, .restricted:
            granted = false
        @unknown default:
            granted = false
        }
        guard granted else {
            throw AppError.audio(.microphonePermissionDenied)
        }
        #else
        throw AppError.audio(.microphonePermissionDenied)
        #endif
    }

    func start() async throws {
        guard !isRunning else { return }
        let generation = lifecycleGeneration
        try await requestMicrophonePermission()
        try Task.checkCancellation()
        guard generation == lifecycleGeneration else { throw CancellationError() }

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .voiceChat,
            options: [.allowBluetoothHFP, .allowBluetoothA2DP]
        )
        try session.setPreferredIOBufferDuration(0.01)
        try session.setActive(true)
        #endif

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let outputFormat = engine.outputNode.outputFormat(forBus: 0)
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0,
              let inputConverter = AVAudioConverter(from: inputFormat, to: modelInputFormat),
              let playbackConverter = AVAudioConverter(from: modelOutputFormat, to: outputFormat) else {
            throw AppError.audio(.invalidFormat)
        }

        if !inputNode.isVoiceProcessingEnabled {
            try inputNode.setVoiceProcessingEnabled(true)
        }

        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: outputFormat)

        let targetFrames = AVAudioFrameCount(inputFormat.sampleRate * 0.04)
        inputNode.installTap(onBus: 0, bufferSize: targetFrames, format: inputFormat) {
            [frameContinuation] buffer, _ in
            do {
                let converted = try inputConverter.converted(buffer)
                frameContinuation.yield(AudioFrame(
                    pcmData: try converted.rawPCMData(),
                    sampleRate: 16_000,
                    channelCount: 1
                ))
            } catch {
                // The call controller will surface engine-level failures from start/playback.
                // A single malformed microphone buffer is safely dropped.
            }
        }

        do {
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            throw AppError.audio(.engineStartFailed(error.localizedDescription))
        }

        self.engine = engine
        playerNode = player
        self.playbackConverter = playbackConverter
        self.inputConverter = inputConverter
        isRunning = true
        registerAudioObservers(engine: engine)
    }

    func enqueueForPlayback(_ frame: AudioFrame) async throws {
        guard isRunning, frame.sampleRate == 24_000 else { return }
        _ = playbackQueue.enqueue(frame)
        try schedulePendingPlayback()
    }

    func interruptPlayback() async {
        playbackGeneration &+= 1
        playbackQueue.removeAll()
        scheduledPlaybackBufferCount = 0
        playerNode?.stop()
        playerNode?.reset()
    }

    func setMuted(_ muted: Bool) async {
        engine?.inputNode.volume = muted ? 0 : 1
    }

    func setSpeakerEnabled(_ enabled: Bool) async throws {
        #if os(iOS)
        try AVAudioSession.sharedInstance().overrideOutputAudioPort(
            enabled ? .speaker : .none
        )
        #else
        // macOS output routing is owned by System Settings. The Mac UI hides
        // this iPhone-specific control through `RealtimeAudioCapabilities`.
        _ = enabled
        #endif
    }

    func stop() async {
        lifecycleGeneration &+= 1
        unregisterAudioObservers()
        teardownEngine(deactivateSession: true)
    }

    private func schedulePendingPlayback() throws {
        guard isRunning, let playerNode, let playbackConverter else { return }
        while scheduledPlaybackBufferCount < 4,
              let frame = playbackQueue.dequeue() {
            let input = try AVAudioPCMBuffer.fromInterleavedPCM(
                frame.pcmData,
                format: modelOutputFormat
            )
            let output = try playbackConverter.converted(input)
            let generation = playbackGeneration
            scheduledPlaybackBufferCount += 1
            playerNode.scheduleBuffer(
                output,
                completionCallbackType: .dataPlayedBack
            ) { [weak self] _ in
                Task {
                    await self?.playbackBufferCompleted(generation: generation)
                }
            }
        }
        if scheduledPlaybackBufferCount > 0, !playerNode.isPlaying {
            playerNode.play()
        }
    }

    private func playbackBufferCompleted(generation: Int) {
        guard generation == playbackGeneration else { return }
        scheduledPlaybackBufferCount = max(0, scheduledPlaybackBufferCount - 1)
        do {
            try schedulePendingPlayback()
        } catch {
            eventContinuation.yield(.failed(message: error.localizedDescription))
        }
    }

    private func registerAudioObservers(engine: AVAudioEngine) {
        guard notificationObservers.isEmpty else { return }
        let center = NotificationCenter.default
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        notificationObservers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: nil
        ) { [weak self] notification in
            let type = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
            let options = (notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue
            Task { await self?.handleInterruption(type: type, options: options) }
        })
        notificationObservers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: session,
            queue: nil
        ) { [weak self] _ in
            Task { await self?.handleRouteChange() }
        })
        notificationObservers.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: session,
            queue: nil
        ) { [weak self] _ in
            Task { await self?.recoverEngine() }
        })
        #endif
        notificationObservers.append(center.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { [weak self] _ in
            // Default input/output switches can leave the engine running while
            // its negotiated formats have changed. Rebuilding also refreshes
            // both PCM converters, so old device formats cannot leak forward.
            Task { await self?.recoverEngine() }
        })
    }

    private func unregisterAudioObservers() {
        let center = NotificationCenter.default
        for observer in notificationObservers { center.removeObserver(observer) }
        notificationObservers.removeAll()
    }

    #if os(iOS)
    /// Internal so the iOS test target can exercise notification decisions without
    /// synthesizing a system-owned AVAudioSession notification.
    func handleInterruption(type: UInt?, options: UInt?) async {
        guard let type,
              let interruption = AVAudioSession.InterruptionType(rawValue: type) else { return }
        switch interruption {
        case .began:
            playerNode?.pause()
            eventContinuation.yield(.interruptionBegan)
        case .ended:
            let shouldResume: Bool
            if let options {
                shouldResume = AVAudioSession.InterruptionOptions(rawValue: options)
                    .contains(.shouldResume)
            } else {
                shouldResume = false
            }
            guard shouldResume else {
                unregisterAudioObservers()
                teardownEngine(deactivateSession: true)
                eventContinuation.yield(.failed(message: "系统音频中断后无法恢复。"))
                return
            }
            do {
                if let engine, !engine.isRunning { try engine.start() }
                if scheduledPlaybackBufferCount > 0 { playerNode?.play() }
                eventContinuation.yield(.recovered)
            } catch {
                eventContinuation.yield(.failed(message: error.localizedDescription))
            }
        @unknown default:
            break
        }
    }
    #endif

    private func handleRouteChange() async {
        eventContinuation.yield(.routeChanged)
        await recoverIfEngineStopped()
    }

    private func recoverIfEngineStopped() async {
        guard isRunning, engine?.isRunning == false else { return }
        await recoverEngine()
    }

    private func recoverEngine() async {
        guard isRunning, !isRecovering else { return }
        isRecovering = true
        unregisterAudioObservers()
        teardownEngine(deactivateSession: false)
        do {
            try await start()
            eventContinuation.yield(.recovered)
        } catch is CancellationError {
            // A user hangup superseded the in-flight engine recovery.
        } catch {
            eventContinuation.yield(.failed(message: error.localizedDescription))
        }
        isRecovering = false
    }

    private func teardownEngine(deactivateSession: Bool) {
        isRunning = false
        playbackGeneration &+= 1
        playbackQueue.removeAll()
        scheduledPlaybackBufferCount = 0
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            playerNode?.stop()
            playerNode?.reset()
            engine.stop()
            if engine.inputNode.isVoiceProcessingEnabled {
                try? engine.inputNode.setVoiceProcessingEnabled(false)
            }
        }
        playerNode = nil
        inputConverter = nil
        playbackConverter = nil
        engine = nil
        guard deactivateSession else { return }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
        #endif
    }
}
