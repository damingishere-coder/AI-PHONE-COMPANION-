import Foundation

/// V1's only concrete realtime provider. All Gemini protocol details stay inside
/// Infrastructure/Voice so Persona, Memory, Relationship, Call Engine and UI only
/// depend on `RealtimeVoiceProvider`.
@MainActor
public final class GeminiLiveProvider: RealtimeVoiceProvider {
    public let events: AsyncStream<RealtimeVoiceEvent>

    private let continuation: AsyncStream<RealtimeVoiceEvent>.Continuation
    private let transport: any GeminiLiveTransport
    private let credentialSource: any GeminiLiveCredentialSource
    private let setupTimeout: Duration
    private var sessionConfiguration: RealtimeSessionConfiguration?
    private var receiveTask: Task<Void, Never>?
    private var turnCompletionTask: Task<Void, Never>?
    private var activeCredential: GeminiLiveCredential?
    private var connected = false
    private var connectionGeneration = 0

    public convenience init(configuration: AppConfiguration) {
        self.init(
            configuration: configuration,
            transport: URLSessionGeminiLiveTransport()
        )
    }

    convenience init(configuration: AppConfiguration, transport: any GeminiLiveTransport) {
        self.init(
            configuration: configuration,
            transport: transport,
            setupTimeout: .seconds(15)
        )
    }

    init(
        configuration: AppConfiguration,
        transport: any GeminiLiveTransport,
        setupTimeout: Duration,
        credentialSource: (any GeminiLiveCredentialSource)? = nil
    ) {
        self.transport = transport
        self.credentialSource = credentialSource
            ?? ConfigurationGeminiLiveCredentialSource(configuration: configuration)
        self.setupTimeout = setupTimeout
        var capturedContinuation: AsyncStream<RealtimeVoiceEvent>.Continuation?
        events = AsyncStream(bufferingPolicy: .bufferingNewest(256)) {
            capturedContinuation = $0
        }
        continuation = capturedContinuation!
    }

    deinit {
        receiveTask?.cancel()
        turnCompletionTask?.cancel()
        continuation.finish()
    }

    public func prepare(configuration: RealtimeSessionConfiguration) async throws {
        guard credentialSource.isConfigured else {
            throw AppError.configuration(.missingRealtimeVoiceAPIKey)
        }
        guard configuration.model == "gemini-3.1-flash-live-preview" else {
            throw AppError.voice(.connectionFailed("V1 只允许使用冻结的实时语音模型。"))
        }
        sessionConfiguration = configuration
        activeCredential = nil
    }

    public func connect(resumeToken: String?) async throws {
        guard let sessionConfiguration else {
            throw AppError.voice(.notPrepared)
        }
        connectionGeneration &+= 1
        let generation = connectionGeneration
        await transport.disconnect()
        receiveTask?.cancel()
        turnCompletionTask?.cancel()
        turnCompletionTask = nil
        connected = false

        if resumeToken == nil || activeCredential == nil {
            activeCredential = try await credentialSource.credentialForNewSession()
        }
        guard let activeCredential else { throw AppError.voice(.notPrepared) }
        let endpoint: String
        let queryName: String
        let credential: String
        switch activeCredential {
        case let .apiKey(value):
            endpoint = GeminiLiveWireProtocol.endpoint
            queryName = "key"
            credential = value
        case let .ephemeralToken(value):
            endpoint = GeminiLiveWireProtocol.constrainedEndpoint
            queryName = "access_token"
            credential = value
        }
        var components = URLComponents(string: endpoint)
        components?.queryItems = [URLQueryItem(
            name: queryName,
            value: credential
        )]
        guard let url = components?.url else {
            throw AppError.voice(.connectionFailed("实时语音地址无效。"))
        }

        do {
            try await transport.connect(to: url)
            try ensureCurrent(generation)
            try await transport.send(GeminiLiveWireProtocol.setupMessage(
                configuration: sessionConfiguration,
                resumeToken: resumeToken
            ))
            try ensureCurrent(generation)

            let setupDeadline = ContinuousClock.now.advanced(by: setupTimeout)
            while !connected {
                try ensureCurrent(generation)
                let envelope = try GeminiLiveWireProtocol.decodeServerMessage(
                    try await receiveSetupMessage(before: setupDeadline)
                )
                try ensureCurrent(generation)
                if envelope.setupComplete != nil {
                    connected = true
                    continuation.yield(.ready)
                } else {
                    process(envelope)
                }
            }

            receiveTask = Task { [weak self] in
                await self?.receiveMessages(generation: generation)
            }
        } catch is CancellationError {
            if generation == connectionGeneration {
                await transport.disconnect()
            }
            throw CancellationError()
        } catch {
            guard generation == connectionGeneration else {
                throw CancellationError()
            }
            await transport.disconnect()
            throw AppError.voice(.connectionFailed(error.localizedDescription))
        }
    }

    public func send(audioFrame: AudioFrame) async throws {
        guard connected else { throw AppError.voice(.notPrepared) }
        try await transport.send(GeminiLiveWireProtocol.audioMessage(audioFrame))
    }

    public func send(contextUpdate: String) async throws {
        guard connected else { throw AppError.voice(.notPrepared) }
        flushPendingTurnCompletion()
        try await transport.send(GeminiLiveWireProtocol.textMessage(contextUpdate))
    }

    public func send(toolResponse: RealtimeToolResponse) async throws {
        guard connected else { throw AppError.voice(.notPrepared) }
        try await transport.send(GeminiLiveWireProtocol.toolResponseMessage(toolResponse))
    }

    public func interrupt() async {
        // Server VAD uses START_OF_ACTIVITY_INTERRUPTS. Its `interrupted` event is
        // converted below so the provider-independent audio layer can clear playback.
    }

    public func disconnect() async {
        connectionGeneration &+= 1
        receiveTask?.cancel()
        receiveTask = nil
        turnCompletionTask?.cancel()
        turnCompletionTask = nil
        connected = false
        await transport.disconnect()
    }

    private func receiveSetupMessage(
        before deadline: ContinuousClock.Instant
    ) async throws -> String {
        let now = ContinuousClock.now
        guard now < deadline else {
            throw AppError.voice(.connectionFailed("实时语音握手超时。"))
        }
        let remaining = now.duration(to: deadline)
        let receiveTask = Task { @MainActor [transport] in
            try await transport.receive()
        }
        let watchdogTask = Task { @MainActor [transport] in
            try? await Task.sleep(for: remaining)
            guard !Task.isCancelled else { return }
            receiveTask.cancel()
            await transport.disconnect()
        }
        defer { watchdogTask.cancel() }
        return try await receiveTask.value
    }

    private func receiveMessages(generation: Int) async {
        do {
            while !Task.isCancelled,
                  connected,
                  generation == connectionGeneration {
                let text = try await transport.receive()
                guard !Task.isCancelled,
                      generation == connectionGeneration else { return }
                process(try GeminiLiveWireProtocol.decodeServerMessage(text))
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled,
                  generation == connectionGeneration else { return }
            connected = false
            continuation.yield(.failed(message: "实时语音连接中断。"))
            continuation.yield(.disconnected(recoverable: true))
        }
    }

    private func ensureCurrent(_ generation: Int) throws {
        guard generation == connectionGeneration, !Task.isCancelled else {
            throw CancellationError()
        }
    }

    private func process(_ envelope: ServerEnvelope) {
        for function in envelope.toolCall?.functionCalls ?? [] {
            continuation.yield(.toolCall(RealtimeToolCall(
                id: function.id,
                name: function.name,
                arguments: function.args ?? [:]
            )))
        }
        if let ids = envelope.toolCallCancellation?.ids, !ids.isEmpty {
            continuation.yield(.toolCallCancelled(ids: ids))
        }

        if let update = envelope.sessionResumptionUpdate,
           update.resumable,
           let token = update.newHandle,
           !token.isEmpty {
            continuation.yield(.sessionResumeToken(token))
        }

        if let goAway = envelope.goAway {
            continuation.yield(.connectionEnding(
                timeLeft: Self.durationSeconds(from: goAway.timeLeft)
            ))
        }

        guard let content = envelope.serverContent else { return }
        if let grounding = content.groundingMetadata {
            let evidence = RealtimeGroundingEvidence(
                queryCount: grounding.webSearchQueries?.count ?? 0,
                sourceCount: grounding.groundingChunks?.filter { $0.web != nil }.count ?? 0
            )
            if evidence.queryCount > 0 || evidence.sourceCount > 0 {
                continuation.yield(.grounding(evidence))
            }
        }
        if turnCompletionTask != nil {
            if content.inputTranscription != nil || content.outputTranscription != nil {
                scheduleDeferredTurnCompletion()
            } else if content.modelTurn != nil || content.interrupted == true {
                flushPendingTurnCompletion()
            }
        }
        if content.interrupted == true {
            continuation.yield(.interrupted)
        }
        if let transcript = content.inputTranscription?.text, !transcript.isEmpty {
            continuation.yield(.inputTranscript(
                transcript,
                isFinal: content.turnComplete == true
            ))
        }
        if let transcript = content.outputTranscription?.text, !transcript.isEmpty {
            continuation.yield(.outputTranscript(
                transcript,
                isFinal: content.turnComplete == true
            ))
        }
        for part in content.modelTurn?.parts ?? [] {
            guard let inlineData = part.inlineData,
                  inlineData.mimeType.hasPrefix("audio/pcm"),
                  let data = Data(base64Encoded: inlineData.data) else { continue }
            continuation.yield(.audio(AudioFrame(
                pcmData: data,
                sampleRate: Self.sampleRate(from: inlineData.mimeType) ?? 24_000,
                channelCount: 1
            )))
        }
        if content.turnComplete == true {
            scheduleDeferredTurnCompletion()
        }
    }

    private func scheduleDeferredTurnCompletion() {
        turnCompletionTask?.cancel()
        let generation = connectionGeneration
        turnCompletionTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled,
                  let self,
                  self.connected,
                  generation == self.connectionGeneration else { return }
            self.turnCompletionTask = nil
            self.continuation.yield(.turnComplete)
        }
    }

    private func flushPendingTurnCompletion() {
        guard turnCompletionTask != nil else { return }
        turnCompletionTask?.cancel()
        turnCompletionTask = nil
        continuation.yield(.turnComplete)
    }

    private static func sampleRate(from mimeType: String) -> Int? {
        guard let range = mimeType.range(of: "rate=") else { return nil }
        return Int(mimeType[range.upperBound...])
    }

    private static func durationSeconds(from value: String?) -> TimeInterval? {
        guard let value, value.hasSuffix("s") else { return nil }
        return TimeInterval(value.dropLast())
    }
}
