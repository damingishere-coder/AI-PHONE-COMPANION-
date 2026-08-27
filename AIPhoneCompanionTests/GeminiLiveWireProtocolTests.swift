import Foundation
import Testing
@testable import AIPhoneCompanionCore

@MainActor
private final class MockGeminiLiveTransport: GeminiLiveTransport {
    var incoming: [String]
    var sent: [String] = []
    var connectedURL: URL?

    init(incoming: [String]) {
        self.incoming = incoming
    }

    func connect(to url: URL) async throws {
        connectedURL = url
    }

    func send(_ text: String) async throws {
        sent.append(text)
    }

    func receive() async throws -> String {
        guard !incoming.isEmpty else {
            try await Task.sleep(for: .seconds(60))
            throw CancellationError()
        }
        return incoming.removeFirst()
    }

    func disconnect() async {}
}

@MainActor
private final class StaleReceiverTransport: GeminiLiveTransport {
    var sent: [String] = []
    var hasStaleReceiver: Bool { staleReceive != nil }
    private var connectionCount = 0
    private var setupPending = false
    private var staleReceive: CheckedContinuation<String, Error>?

    func connect(to url: URL) async throws {
        connectionCount += 1
        setupPending = true
        if connectionCount == 2, let staleReceive {
            self.staleReceive = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(20))
                staleReceive.resume(throwing: URLError(.cancelled))
            }
        }
    }

    func send(_ text: String) async throws {
        sent.append(text)
    }

    func receive() async throws -> String {
        if setupPending {
            setupPending = false
            return "{\"setupComplete\":{}}"
        }
        if connectionCount == 1 {
            return try await withCheckedThrowingContinuation { continuation in
                staleReceive = continuation
            }
        }
        try await Task.sleep(for: .seconds(60))
        throw CancellationError()
    }

    func disconnect() async {}
}

struct GeminiLiveWireProtocolTests {
    private let configuration = RealtimeSessionConfiguration(
        systemInstruction: "这是一通电话。",
        voiceId: CuratedVoice.maleA.rawValue,
        model: "gemini-3.1-flash-live-preview"
    )

    @Test("Each curated voice maps to its provider voice", arguments: [
        (CuratedVoice.maleA, "Charon"),
        (CuratedVoice.femaleA, "Kore"),
        (CuratedVoice.softA, "Achernar"),
    ])
    func mapsCuratedVoice(input: (CuratedVoice, String)) throws {
        let text = try GeminiLiveWireProtocol.setupMessage(
            configuration: RealtimeSessionConfiguration(
                systemInstruction: configuration.systemInstruction,
                voiceId: input.0.rawValue,
                model: configuration.model
            ),
            resumeToken: nil
        )
        let data = try #require(text.data(using: .utf8))
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let setup = try #require(root["setup"] as? [String: Any])
        let generation = try #require(setup["generationConfig"] as? [String: Any])
        let speech = try #require(generation["speechConfig"] as? [String: Any])
        let voice = try #require(speech["voiceConfig"] as? [String: Any])
        let prebuilt = try #require(voice["prebuiltVoiceConfig"] as? [String: Any])
        #expect(prebuilt["voiceName"] as? String == input.1)
    }

    @Test("Setup freezes the V1 model, audio response, transcripts and server interruption")
    func buildsSetup() throws {
        let text = try GeminiLiveWireProtocol.setupMessage(
            configuration: configuration,
            resumeToken: nil
        )
        let data = try #require(text.data(using: .utf8))
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let setup = try #require(root["setup"] as? [String: Any])
        #expect(setup["model"] as? String == "models/gemini-3.1-flash-live-preview")
        let generation = try #require(setup["generationConfig"] as? [String: Any])
        #expect(generation["responseModalities"] as? [String] == ["AUDIO"])
        #expect(setup["inputAudioTranscription"] != nil)
        #expect(setup["outputAudioTranscription"] != nil)
        let realtime = try #require(setup["realtimeInputConfig"] as? [String: Any])
        #expect(realtime["activityHandling"] as? String == "START_OF_ACTIVITY_INTERRUPTS")
        let compression = try #require(setup["contextWindowCompression"] as? [String: Any])
        #expect(compression["triggerTokens"] as? String == "25000")
        let sliding = try #require(compression["slidingWindow"] as? [String: Any])
        #expect(sliding["targetTokens"] as? String == "8000")
        let resumption = try #require(setup["sessionResumption"] as? [String: Any])
        #expect(resumption["handle"] == nil)
    }

    @Test("A reconnect setup passes the latest session resumption handle")
    func buildsResumptionSetup() throws {
        let text = try GeminiLiveWireProtocol.setupMessage(
            configuration: configuration,
            resumeToken: "resume-latest"
        )
        let data = try #require(text.data(using: .utf8))
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let setup = try #require(root["setup"] as? [String: Any])
        let resumption = try #require(setup["sessionResumption"] as? [String: Any])
        #expect(resumption["handle"] as? String == "resume-latest")
    }

    @Test("Setup enables only V1 Search and the provider-independent time function")
    func buildsToolSetup() throws {
        let toolConfiguration = RealtimeSessionConfiguration(
            systemInstruction: configuration.systemInstruction,
            voiceId: configuration.voiceId,
            model: configuration.model,
            builtInTools: [.webSearch],
            functionTools: RealtimeToolExecutor.v1FunctionDefinitions
        )
        let text = try GeminiLiveWireProtocol.setupMessage(
            configuration: toolConfiguration,
            resumeToken: nil
        )
        let data = try #require(text.data(using: .utf8))
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let setup = try #require(root["setup"] as? [String: Any])
        let tools = try #require(setup["tools"] as? [[String: Any]])
        #expect(tools.count == 2)
        #expect(tools.contains { $0["googleSearch"] != nil })
        let functionsTool = try #require(tools.first { $0["functionDeclarations"] != nil })
        let functions = try #require(functionsTool["functionDeclarations"] as? [[String: Any]])
        #expect(functions.count == 1)
        #expect(functions[0]["name"] as? String == RealtimeToolExecutor.currentLocalTimeName)
        let parameters = try #require(functions[0]["parameters"] as? [String: Any])
        #expect(parameters["type"] as? String == "OBJECT")
        #expect(parameters["required"] as? [String] == ["timeZone"])
    }

    @Test("Tool calls decode and matching function responses encode on dedicated messages")
    func toolWireMessages() throws {
        let server = try GeminiLiveWireProtocol.decodeServerMessage("""
        {"toolCall":{"functionCalls":[{"id":"weather-1","name":"get_current_local_time","args":{"timeZone":"Asia/Shanghai"}}]}}
        """)
        let call = try #require(server.toolCall?.functionCalls.first)
        #expect(call.id == "weather-1")
        #expect(call.args?["timeZone"] == .string("Asia/Shanghai"))

        let encoded = try GeminiLiveWireProtocol.toolResponseMessage(RealtimeToolResponse(
            callId: call.id,
            name: call.name,
            response: ["ok": .bool(true), "localTime": .string("2026-08-21 12:00")]
        ))
        let data = try #require(encoded.data(using: .utf8))
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let toolResponse = try #require(root["toolResponse"] as? [String: Any])
        let responses = try #require(toolResponse["functionResponses"] as? [[String: Any]])
        #expect(responses.first?["id"] as? String == "weather-1")
        #expect(responses.first?["name"] as? String == RealtimeToolExecutor.currentLocalTimeName)
    }

    @Test("Microphone frames serialize as 16 kHz PCM")
    func buildsAudioInput() throws {
        let payload = Data([0x01, 0x02, 0x03, 0x04])
        let text = try GeminiLiveWireProtocol.audioMessage(AudioFrame(
            pcmData: payload,
            sampleRate: 16_000,
            channelCount: 1
        ))
        let data = try #require(text.data(using: .utf8))
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let realtime = try #require(root["realtimeInput"] as? [String: Any])
        let audio = try #require(realtime["audio"] as? [String: Any])
        #expect(audio["mimeType"] as? String == "audio/pcm;rate=16000")
        #expect(audio["data"] as? String == payload.base64EncodedString())
    }

    @Test("Server audio, transcripts and interruption decode without product-layer SDK types")
    func decodesServerContent() throws {
        let audio = Data([0x10, 0x20]).base64EncodedString()
        let message = """
        {"serverContent":{"modelTurn":{"parts":[{"inlineData":{"mimeType":"audio/pcm;rate=24000","data":"\(audio)"}}]},"interrupted":true,"inputTranscription":{"text":"你好"},"outputTranscription":{"text":"喂？"},"groundingMetadata":{"webSearchQueries":["深圳天气"],"groundingChunks":[{"web":{"uri":"https://example.com","title":"天气"}}]},"turnComplete":true}}
        """
        let decoded = try GeminiLiveWireProtocol.decodeServerMessage(message)
        #expect(decoded.serverContent?.interrupted == true)
        #expect(decoded.serverContent?.inputTranscription?.text == "你好")
        #expect(decoded.serverContent?.outputTranscription?.text == "喂？")
        #expect(decoded.serverContent?.modelTurn?.parts.first?.inlineData?.data == audio)
        #expect(decoded.serverContent?.groundingMetadata?.webSearchQueries == ["深圳天气"])
        #expect(decoded.serverContent?.groundingMetadata?.groundingChunks?.first?.web?.title == "天气")
    }

    @Test("Provider waits for setupComplete and sends only through its transport")
    @MainActor
    func connectsProvider() async throws {
        let transport = MockGeminiLiveTransport(incoming: ["{\"setupComplete\":{}}"])
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: "test-key"),
            transport: transport
        )
        var events = provider.events.makeAsyncIterator()
        try await provider.prepare(configuration: configuration)
        try await provider.connect(resumeToken: nil)

        #expect(await events.next() == .ready)
        #expect(transport.sent.count == 1)
        #expect(transport.connectedURL?.absoluteString.contains("key=test-key") == true)
        try await provider.send(audioFrame: AudioFrame(
            pcmData: Data([0, 1]),
            sampleRate: 16_000,
            channelCount: 1
        ))
        #expect(transport.sent.count == 2)
        await provider.disconnect()
    }

    @Test("Provider uses the constrained endpoint for an ephemeral client token")
    @MainActor
    func connectsWithEphemeralToken() async throws {
        let transport = MockGeminiLiveTransport(incoming: ["{\"setupComplete\":{}}"])
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(
                realtimeVoiceAPIKey: nil,
                realtimeVoiceEphemeralToken: "short-lived-token"
            ),
            transport: transport
        )
        try await provider.prepare(configuration: configuration)
        try await provider.connect(resumeToken: nil)

        let url = try #require(transport.connectedURL?.absoluteString)
        #expect(url.contains("BidiGenerateContentConstrained"))
        #expect(url.contains("access_token=short-lived-token"))
        #expect(!url.contains("?key="))
        await provider.disconnect()
    }

    @Test("Provider maps server interruption, transcripts, PCM and resumption handles")
    @MainActor
    func mapsProviderEvents() async throws {
        let audio = Data([0x01, 0x02]).base64EncodedString()
        let serverContent = """
        {"serverContent":{"interrupted":true,"inputTranscription":{"text":"你好"},"outputTranscription":{"text":"喂？"},"modelTurn":{"parts":[{"inlineData":{"mimeType":"audio/pcm;rate=24000","data":"\(audio)"}}]}}}
        """
        let resumption = """
        {"sessionResumptionUpdate":{"newHandle":"resume-1","resumable":true}}
        """
        let transport = MockGeminiLiveTransport(incoming: [
            "{\"setupComplete\":{}}",
            resumption,
            serverContent
        ])
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: "test-key"),
            transport: transport
        )
        var events = provider.events.makeAsyncIterator()
        try await provider.prepare(configuration: configuration)
        try await provider.connect(resumeToken: nil)

        #expect(await events.next() == .ready)
        #expect(await events.next() == .sessionResumeToken("resume-1"))
        #expect(await events.next() == .interrupted)
        #expect(await events.next() == .inputTranscript("你好", isFinal: false))
        #expect(await events.next() == .outputTranscript("喂？", isFinal: false))
        #expect(await events.next() == .audio(AudioFrame(
            pcmData: Data([0x01, 0x02]),
            sampleRate: 24_000,
            channelCount: 1
        )))
        await provider.disconnect()
    }

    @Test("Provider preserves a transcript turn boundary even when final content has no text")
    @MainActor
    func mapsTurnCompleteWithoutText() async throws {
        let transport = MockGeminiLiveTransport(incoming: [
            "{\"setupComplete\":{}}",
            "{\"serverContent\":{\"inputTranscription\":{\"text\":\"第一句\"}}}",
            "{\"serverContent\":{\"turnComplete\":true}}"
        ])
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: "test-key"),
            transport: transport
        )
        var events = provider.events.makeAsyncIterator()
        try await provider.prepare(configuration: configuration)
        try await provider.connect(resumeToken: nil)

        #expect(await events.next() == .ready)
        #expect(await events.next() == .inputTranscript("第一句", isFinal: false))
        #expect(await events.next() == .turnComplete)
        await provider.disconnect()
    }

    @Test("Provider delivers a late output transcript before its turn boundary")
    @MainActor
    func ordersLateOutputTranscriptBeforeTurnComplete() async throws {
        let transport = MockGeminiLiveTransport(incoming: [
            "{\"setupComplete\":{}}",
            "{\"serverContent\":{\"turnComplete\":true}}",
            "{\"serverContent\":{\"outputTranscription\":{\"text\":\"迟到的尾句\"}}}"
        ])
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: "test-key"),
            transport: transport
        )
        var events = provider.events.makeAsyncIterator()
        try await provider.prepare(configuration: configuration)
        try await provider.connect(resumeToken: nil)

        #expect(await events.next() == .ready)
        #expect(await events.next() == .outputTranscript("迟到的尾句", isFinal: false))
        #expect(await events.next() == .turnComplete)
        await provider.disconnect()
    }

    @Test("Provider maps function calls and cancellation to generic events")
    @MainActor
    func mapsToolEvents() async throws {
        let transport = MockGeminiLiveTransport(incoming: [
            "{\"setupComplete\":{}}",
            "{\"serverContent\":{\"groundingMetadata\":{\"webSearchQueries\":[\"实时天气\"],\"groundingChunks\":[{\"web\":{\"uri\":\"https://example.com\"}}]}}}",
            "{\"toolCall\":{\"functionCalls\":[{\"id\":\"call-7\",\"name\":\"get_current_local_time\",\"args\":{}}]}}",
            "{\"toolCallCancellation\":{\"ids\":[\"call-7\"]}}"
        ])
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: "test-key"),
            transport: transport
        )
        var events = provider.events.makeAsyncIterator()
        try await provider.prepare(configuration: configuration)
        try await provider.connect(resumeToken: nil)

        #expect(await events.next() == .ready)
        #expect(await events.next() == .grounding(RealtimeGroundingEvidence(
            queryCount: 1,
            sourceCount: 1
        )))
        #expect(await events.next() == .toolCall(RealtimeToolCall(
            id: "call-7",
            name: "get_current_local_time",
            arguments: [:]
        )))
        #expect(await events.next() == .toolCallCancelled(ids: ["call-7"]))
        await provider.disconnect()
    }

    @Test("Provider surfaces GoAway early enough for proactive reconnection")
    @MainActor
    func mapsGoAway() async throws {
        let transport = MockGeminiLiveTransport(incoming: [
            "{\"setupComplete\":{}}",
            "{\"goAway\":{\"timeLeft\":\"4.5s\"}}"
        ])
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: "test-key"),
            transport: transport
        )
        var events = provider.events.makeAsyncIterator()
        try await provider.prepare(configuration: configuration)
        try await provider.connect(resumeToken: nil)

        #expect(await events.next() == .ready)
        #expect(await events.next() == .connectionEnding(timeLeft: 4.5))
        await provider.disconnect()
    }

    @Test("A stale receiver error cannot tear down a resumed connection")
    @MainActor
    func ignoresStaleReceiverFailure() async throws {
        let transport = StaleReceiverTransport()
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: "test-key"),
            transport: transport
        )
        var events = provider.events.makeAsyncIterator()
        try await provider.prepare(configuration: configuration)
        try await provider.connect(resumeToken: nil)
        #expect(await events.next() == .ready)

        for _ in 0 ..< 20 where !transport.hasStaleReceiver {
            await Task.yield()
        }
        #expect(transport.hasStaleReceiver)
        try await provider.connect(resumeToken: "resume-latest")
        #expect(await events.next() == .ready)
        try await Task.sleep(for: .milliseconds(40))

        try await provider.send(contextUpdate: "恢复后仍可发送")
        #expect(transport.sent.count == 3)
        await provider.disconnect()
    }

    @Test("Provider setup has a bounded handshake timeout")
    @MainActor
    func setupTimeout() async throws {
        let transport = MockGeminiLiveTransport(incoming: [])
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: "test-key"),
            transport: transport,
            setupTimeout: .milliseconds(20)
        )
        try await provider.prepare(configuration: configuration)
        let clock = ContinuousClock()
        let started = clock.now

        do {
            try await provider.connect(resumeToken: nil)
            Issue.record("Expected setup timeout")
        } catch {
            #expect(started.duration(to: clock.now) < .seconds(1))
        }
        await provider.disconnect()
    }
}
