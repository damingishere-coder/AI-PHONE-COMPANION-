import Combine
import Foundation

@MainActor
final class LiveCallController: ObservableObject {
    @Published private(set) var session: CallSessionStateMachine
    @Published private(set) var clock = Date.now
    @Published private(set) var errorMessage: String?
    @Published private(set) var inputTranscript: [String] = []
    @Published private(set) var outputTranscript: [String] = []
    @Published private(set) var transcriptTurns: [ConversationTurn] = []
    @Published private(set) var requestedEndReason: CallEndReason?

    let audioCapabilities: RealtimeAudioCapabilities

    private let companion: CompanionTA
    private let appConfiguration: AppConfiguration
    private let provider: any RealtimeVoiceProvider
    private let audioService: (any RealtimeAudioService)?
    private let ringtoneService: any CallRingtoneService
    private let ringCount: Int
    private let logger = AppLogger(category: "CallLifecycle")
    private let toolExecutor = RealtimeToolExecutor()
    private var behaviorEngine: CallBehaviorEngine
    private var latestResumeToken: String?
    private var eventTask: Task<Void, Never>?
    private var audioEventTask: Task<Void, Never>?
    private var microphoneTask: Task<Void, Never>?
    private var timerTask: Task<Void, Never>?
    private var recoveryTask: Task<Void, Never>?
    private var finalRecord: CallRecord?
    private var userIsEnding = false
    private var audioInterruptionActive = false
    private var transcriptAccumulator = TranscriptAccumulator()

    convenience init(
        companion: CompanionTA,
        configuration: AppConfiguration = .fromEnvironment()
    ) {
        let behaviorConfiguration = CallBehaviorConfiguration.v1
        self.init(
            companion: companion,
            configuration: configuration,
            provider: DefaultRealtimeVoiceProviderFactory().make(configuration: configuration),
            audioService: try? DefaultRealtimeAudioServiceFactory().make(),
            ringtoneService: DefaultCallRingtoneServiceFactory().make(),
            behaviorConfiguration: behaviorConfiguration,
            ringCount: RingCountPicker.random(in: behaviorConfiguration.ringCountRange)
        )
    }

    convenience init(
        companion: CompanionTA,
        environment: TayaAppEnvironment
    ) {
        let behaviorConfiguration = CallBehaviorConfiguration.v1
        self.init(
            companion: companion,
            configuration: environment.configuration,
            provider: environment.makeVoiceProvider(),
            audioService: try? environment.makeAudioService(),
            ringtoneService: environment.makeRingtoneService(),
            behaviorConfiguration: behaviorConfiguration,
            ringCount: RingCountPicker.random(in: behaviorConfiguration.ringCountRange)
        )
    }

    init(
        companion: CompanionTA,
        configuration: AppConfiguration,
        provider: any RealtimeVoiceProvider,
        audioService: (any RealtimeAudioService)?,
        ringtoneService: any CallRingtoneService,
        behaviorConfiguration: CallBehaviorConfiguration = .v1,
        ringCount: Int
    ) {
        precondition(behaviorConfiguration.ringCountRange.contains(ringCount))
        self.companion = companion
        appConfiguration = configuration
        session = CallSessionStateMachine(taId: companion.id)
        self.provider = provider
        self.audioService = audioService
        audioCapabilities = audioService?.capabilities ?? []
        self.ringtoneService = ringtoneService
        behaviorEngine = CallBehaviorEngine(configuration: behaviorConfiguration)
        self.ringCount = ringCount
    }

    var statusText: String {
        if let errorMessage { return errorMessage }
        switch session.phase {
        case .idle, .ringing: return "正在呼叫…"
        case .connected:
            let seconds = max(0, Int(session.elapsed(at: clock)))
            return String(format: "%02d:%02d", seconds / 60, seconds % 60)
        case .ended: return "通话结束"
        }
    }

    func start(
        relationshipHistory: [RelationshipEvent],
        memoryContext: RetrievedMemoryContext
    ) async {
        guard session.phase == .idle else { return }
        session.start()
        guard let audioService else {
            errorMessage = AppError.audio(.invalidFormat).localizedDescription
            requestedEndReason = .audioFailure
            return
        }

        eventTask = Task { [weak self] in
            guard let self else { return }
            for await event in provider.events {
                guard !Task.isCancelled else { return }
                await handle(event)
            }
        }
        audioEventTask = Task { [weak self] in
            guard let self else { return }
            for await event in audioService.events {
                guard !Task.isCancelled else { return }
                await handleAudio(event)
            }
        }

        let instruction = PersonaInstructionBuilder().build(
            companion: companion,
            relationshipHistory: relationshipHistory,
            memories: memoryContext.memories,
            futureEvents: memoryContext.futureEvents
        )

        do {
            try await provider.prepare(configuration: RealtimeSessionConfiguration(
                systemInstruction: instruction,
                voiceId: companion.voiceId,
                model: appConfiguration.realtimeVoiceModel,
                builtInTools: appConfiguration.realtimeVoiceSearchEnabled ? [.webSearch] : [],
                functionTools: RealtimeToolExecutor.v1FunctionDefinitions
            ))
            try await audioService.requestMicrophonePermission()
            async let rings: Void = ringtoneService.play(ringCount: ringCount)
            async let connection: Void = provider.connect(resumeToken: nil)
            _ = try await (rings, connection)
            guard !userIsEnding, !Task.isCancelled else {
                await provider.disconnect()
                return
            }

            try await audioService.start()
            guard !userIsEnding, !Task.isCancelled else {
                await audioService.stop()
                await provider.disconnect()
                return
            }
            startMicrophone(audioService)
            let connectedAt = Date.now
            session.connect(at: connectedAt)
            behaviorEngine.connected(at: connectedAt)
            startTimer()
            try await provider.send(
                contextUpdate: "电话刚刚接通。现在立刻用极短、自然的中文说一声“喂？”，不要自我介绍。"
            )
        } catch is CancellationError {
            await ringtoneService.stop()
            await provider.disconnect()
            await audioService.stop()
        } catch {
            errorMessage = CallErrorMessageMapper.message(for: error)
            if let appError = error as? AppError, case .audio = appError {
                requestedEndReason = .audioFailure
            } else {
                requestedEndReason = .providerFailure
            }
            await ringtoneService.stop()
            await provider.disconnect()
            await audioService.stop()
        }
    }

    func toggleMute() async {
        session.toggleMute()
        await audioService?.setMuted(session.isMuted)
    }

    func toggleSpeaker() async {
        guard audioCapabilities.contains(.speakerOverride) else { return }
        session.toggleSpeaker()
        do {
            try await audioService?.setSpeakerEnabled(session.isSpeakerEnabled)
        } catch {
            errorMessage = CallErrorMessageMapper.message(for: error)
        }
    }

    func applicationPhaseChanged(isActive: Bool) {
        clock = .now
        logger.info(isActive ? "实时通话进入前台" : "实时通话进入后台")
    }

    func end(reason: CallEndReason = .userEnded) async -> CallRecord? {
        if let finalRecord { return finalRecord }
        userIsEnding = true
        requestedEndReason = nil
        eventTask?.cancel()
        audioEventTask?.cancel()
        microphoneTask?.cancel()
        timerTask?.cancel()
        recoveryTask?.cancel()
        await ringtoneService.stop()
        await provider.disconnect()
        await audioService?.stop()
        transcriptTurns = transcriptAccumulator.finish()
        synchronizeTranscriptViews()
        finalRecord = session.end(reason: reason)
        return finalRecord
    }

    func transcript(for record: CallRecord) -> CallTranscript {
        CallTranscript(
            callId: record.id,
            taId: record.taId,
            startedAt: record.startedAt,
            endedAt: record.endedAt ?? .now,
            turns: transcriptTurns
        )
    }

    func cancelWithoutSaving() async {
        guard !session.isEnded else { return }
        userIsEnding = true
        eventTask?.cancel()
        audioEventTask?.cancel()
        microphoneTask?.cancel()
        timerTask?.cancel()
        recoveryTask?.cancel()
        await ringtoneService.stop()
        await provider.disconnect()
        await audioService?.stop()
    }

    private func startMicrophone(_ audioService: any RealtimeAudioService) {
        microphoneTask?.cancel()
        microphoneTask = Task { [weak self] in
            guard let self else { return }
            for await frame in audioService.microphoneFrames {
                guard !Task.isCancelled else { return }
                // Enforce mute at the provider boundary as well as in the audio
                // engine. AVAudioEngine may rebuild after an interruption and an
                // input-node volume change must never be the only privacy guard.
                guard !session.isMuted else { continue }
                do {
                    try await provider.send(audioFrame: frame)
                } catch {
                    beginRecovery(after: error)
                    return
                }
            }
        }
    }

    private func startTimer() {
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let now = Date.now
                clock = now
                await handleBehaviorActions(behaviorEngine.actions(at: now))
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func handleBehaviorActions(_ actions: [CallBehaviorAction]) async {
        for action in actions {
            guard !userIsEnding else { return }
            switch action {
            case .requestContextualNudge:
                do {
                    try await provider.send(contextUpdate: """
                    用户和你现在都安静了一小段时间。结合刚才真实对话的上下文，\
                    自然地说一句很短的话继续交流。不要使用固定模板，不要每次重复同一句。
                    """)
                } catch {
                    beginRecovery(after: error)
                }
            case .requestNaturalGoodbye:
                do {
                    try await provider.send(contextUpdate: """
                    双方已经持续沉默很久。现在用一句非常短、自然、不责怪用户的话结束这通电话，\
                    例如表达“那我先挂啦”的意思；只说结束语，不再开启新话题。
                    """)
                } catch {
                    beginRecovery(after: error)
                }
            case .requestMaximumDurationGoodbye:
                do {
                    try await provider.send(contextUpdate: """
                    这通电话已经接近一小时上限。现在用一句很短、自然的中文和用户告别，\
                    不要提及系统限制、计时器或技术原因，也不要开启新话题。
                    """)
                } catch {
                    beginRecovery(after: error)
                }
            case .endAfterSilence:
                requestedEndReason = .silenceTimeout
            case .endAtMaximumDuration:
                requestedEndReason = .maximumDuration
            }
        }
    }

    private func handle(_ event: RealtimeVoiceEvent) async {
        switch event {
        case .ready:
            break
        case let .audio(frame):
            behaviorEngine.recordCompanionActivity()
            do {
                try await audioService?.enqueueForPlayback(frame)
            } catch {
                errorMessage = CallErrorMessageMapper.message(for: error)
                requestedEndReason = .audioFailure
            }
        case let .inputTranscript(text, isFinal):
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            transcriptAccumulator.receive(role: .user, fragment: text, isFinal: isFinal)
            transcriptTurns = transcriptAccumulator.snapshot
            synchronizeTranscriptViews()
            behaviorEngine.recordUserActivity()
        case let .outputTranscript(text, isFinal):
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            transcriptAccumulator.receive(role: .companion, fragment: text, isFinal: isFinal)
            transcriptTurns = transcriptAccumulator.snapshot
            synchronizeTranscriptViews()
            behaviorEngine.recordCompanionActivity()
        case .turnComplete:
            transcriptTurns = transcriptAccumulator.completeTurn()
            synchronizeTranscriptViews()
        case let .toolCall(call):
            do {
                try await provider.send(toolResponse: toolExecutor.execute(call))
            } catch {
                beginRecovery(after: error)
            }
        case .toolCallCancelled:
            // V1 tools are read-only and complete immediately, so cancellation
            // has no side effect to roll back.
            break
        case .grounding:
            // Grounding evidence is retained as a provider-level audit signal;
            // V1's phone UI intentionally does not expose tool diagnostics.
            break
        case .interrupted:
            behaviorEngine.recordUserActivity()
            await audioService?.interruptPlayback()
        case let .sessionResumeToken(token):
            latestResumeToken = token
        case .connectionEnding:
            beginRecovery(statusMessage: nil)
        case .failed:
            if !userIsEnding, recoveryTask == nil {
                errorMessage = "实时语音暂时不可用，请稍后重试。"
            }
        case let .disconnected(recoverable):
            guard !userIsEnding else { return }
            if recoverable {
                beginRecovery()
            } else {
                errorMessage = "通话异常断开"
                requestedEndReason = .providerFailure
            }
        }
    }

    private func synchronizeTranscriptViews() {
        inputTranscript = transcriptTurns.filter { $0.role == .user }.map(\.text)
        outputTranscript = transcriptTurns.filter { $0.role == .companion }.map(\.text)
    }

    private func handleAudio(_ event: RealtimeAudioEvent) async {
        guard !userIsEnding else { return }
        switch event {
        case .interruptionBegan:
            audioInterruptionActive = true
            if recoveryTask == nil { errorMessage = "系统音频暂时中断" }
        case .recovered:
            if audioInterruptionActive, recoveryTask == nil { errorMessage = nil }
            audioInterruptionActive = false
            await audioService?.setMuted(session.isMuted)
            if audioCapabilities.contains(.speakerOverride) {
                do {
                    try await audioService?.setSpeakerEnabled(session.isSpeakerEnabled)
                } catch {
                    errorMessage = CallErrorMessageMapper.message(for: error)
                }
            }
        case .routeChanged:
            break
        case .failed:
            audioInterruptionActive = false
            errorMessage = "电话音频异常，请挂断后重试。"
            requestedEndReason = .audioFailure
        }
    }

    private func beginRecovery(
        after error: Error? = nil,
        statusMessage: String? = "网络连接中断，正在恢复…"
    ) {
        guard !userIsEnding,
              session.phase == .connected else {
            if let error, !userIsEnding {
                errorMessage = CallErrorMessageMapper.message(for: error)
            }
            return
        }
        guard recoveryTask == nil else { return }
        microphoneTask?.cancel()
        microphoneTask = nil
        if let statusMessage { errorMessage = statusMessage }
        recoveryTask = Task { [weak self] in
            await self?.runRecovery()
        }
    }

    private func runRecovery() async {
        var recovery = ConnectionRecoveryStateMachine()
        while !Task.isCancelled, !userIsEnding {
            switch recovery.nextDecision() {
            case .attempt:
                do {
                    try await connectBeforeDeadline(
                        recovery.deadline,
                        resumeToken: latestResumeToken
                    )
                    guard !Task.isCancelled, !userIsEnding else { return }
                    session.recordSuccessfulReconnect()
                    behaviorEngine.recordConnectionRecovered()
                    errorMessage = nil
                    if let audioService { startMicrophone(audioService) }
                    recoveryTask = nil
                    return
                } catch is CancellationError {
                    return
                } catch {
                    if Date.now >= recovery.deadline { continue }
                }
            case let .wait(seconds):
                let milliseconds = Int64(max(1, seconds * 1_000))
                try? await Task.sleep(for: .milliseconds(milliseconds))
            case .giveUp:
                errorMessage = "网络异常，10 秒内恢复失败"
                recoveryTask = nil
                requestedEndReason = .networkFailure
                return
            }
        }
    }

    private func connectBeforeDeadline(
        _ deadline: Date,
        resumeToken: String?
    ) async throws {
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0 else { throw CancellationError() }

        let connectionTask = Task { @MainActor [provider] in
            try await provider.connect(resumeToken: resumeToken)
        }
        let watchdogTask = Task { @MainActor [provider] in
            let milliseconds = Int64(max(1, remaining * 1_000))
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard !Task.isCancelled else { return }
            connectionTask.cancel()
            await provider.disconnect()
        }
        defer { watchdogTask.cancel() }
        try await connectionTask.value
    }
}
