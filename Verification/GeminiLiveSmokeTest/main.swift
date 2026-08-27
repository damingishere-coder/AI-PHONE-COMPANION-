import AIPhoneCompanionCore
import Foundation

private enum SmokeTestError: LocalizedError {
    case missingAPIKey
    case timeout(String)
    case provider(String)
    case emptyAudio
    case missingTranscript
    case missingResumeToken
    case invalidInterruptionFixture
    case interruptionNotObserved
    case groundingNotObserved
    case functionCallNotObserved

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            "缺少 GEMINI_API_KEY 或 GEMINI_EPHEMERAL_TOKEN。请只在本机环境变量中配置，不要写入源码。"
        case let .timeout(stage):
            "Gemini Live \(stage) 超时。"
        case let .provider(message):
            "Gemini Live 返回错误：\(message)"
        case .emptyAudio:
            "Gemini Live 没有返回有效 PCM 音频。"
        case .missingTranscript:
            "Gemini Live 没有返回输出转写。"
        case .missingResumeToken:
            "Gemini Live 没有返回 Session Resumption handle。"
        case .invalidInterruptionFixture:
            "用户打断测试音频不是有效的 16 kHz / 16-bit / mono WAV。"
        case .interruptionNotObserved:
            "Gemini Live 没有报告用户打断。"
        case .groundingNotObserved:
            "Gemini Live 没有返回 Search grounding 证据。"
        case .functionCallNotObserved:
            "Gemini Live 没有调用当前时间函数。"
        }
    }
}

private struct TurnObservation {
    var audioBytes = 0
    var audioFrames = 0
    var transcript = ""
    var resumeToken: String?
    var groundingQueryCount = 0
    var groundingSourceCount = 0
    var functionCallObserved = false
}

@main
struct GeminiLiveSmokeTest {
    @MainActor
    static func main() async {
        var stage = "初始化"
        do {
            let configuration = AppConfiguration.fromEnvironment()
            guard configuration.realtimeVoiceAPIKey != nil
                    || configuration.realtimeVoiceEphemeralToken != nil else {
                throw SmokeTestError.missingAPIKey
            }

            let environment = ProcessInfo.processInfo.environment
            let verifyCore = environment["GEMINI_VERIFY_CORE"] != "0"
            let verifyTools = environment["GEMINI_VERIFY_TOOLS"] == "1"
            let verifySearch = verifyTools && environment["GEMINI_VERIFY_SEARCH"] != "0"
            let verifyFunction = verifyTools && environment["GEMINI_VERIFY_FUNCTION"] != "0"
            guard verifyCore || verifyTools else {
                throw SmokeTestError.provider("至少需要启用核心电话能力或工具能力验证。")
            }
            guard !verifyTools || verifySearch || verifyFunction else {
                throw SmokeTestError.provider("工具验证至少需要启用搜索或函数调用。")
            }

            let provider = RealtimeVoiceProviderFactory.make(configuration: configuration)
            var summaries: [String] = []

            if verifyCore {
                try await provider.prepare(configuration: RealtimeSessionConfiguration(
                    systemInstruction: "这是一通电话。只用自然、极短的中文口语回应；只有验证指令明确要求连续报数时，持续报数直到被打断。",
                    voiceId: CuratedVoice.maleA.rawValue,
                    model: "gemini-3.1-flash-live-preview"
                ))

                stage = "首轮握手"
                try await withTimeout(seconds: 20, stage: "握手") {
                    try await provider.connect(resumeToken: nil)
                }
                stage = "首轮音频"
                try await provider.send(contextUpdate: "电话接通了，只说一声“喂？”。")

                let firstTurn = try await observeCompletedTurn(
                    provider.events,
                    timeoutSeconds: 30
                )
                try validate(firstTurn)
                let resumeToken = if let token = firstTurn.resumeToken {
                    token
                } else {
                    try await waitForResumeToken(provider.events, timeoutSeconds: 10)
                }

                await provider.disconnect()
                stage = "Session Resumption"
                try await withTimeout(seconds: 20, stage: "Session Resumption") {
                    try await provider.connect(resumeToken: resumeToken)
                }
                try await provider.send(contextUpdate: "继续这通电话，只说一句“我还在”。")

                stage = "恢复后音频"
                let resumedTurn = try await observeCompletedTurn(
                    provider.events,
                    timeoutSeconds: 30
                )
                try validate(resumedTurn)

                var interruptionSummary = ""
                if let fixturePath = environment["GEMINI_INTERRUPT_WAV"],
                   !fixturePath.isEmpty {
                    let userSpeechPCM = try readPCMData(fromWAVAt: fixturePath)
                    try await provider.send(
                        contextUpdate: "验证用户打断：从一连续数到一百，中间不要停。"
                    )
                    stage = "用户打断"
                    let latencyMilliseconds = try await observeInterruption(
                        provider: provider,
                        userSpeechPCM: userSpeechPCM,
                        timeoutSeconds: 20
                    )
                    interruptionSummary = "；服务端检测到实时用户打断（约 \(latencyMilliseconds) ms）"
                }

                summaries.append(
                    "核心电话能力：首轮收到 \(firstTurn.audioBytes) 字节 / "
                        + "\(firstTurn.audioFrames) 帧 24 kHz PCM，输出转写有效；"
                        + "Session Resumption 后收到 \(resumedTurn.audioBytes) 字节 / "
                        + "\(resumedTurn.audioFrames) 帧音频，输出转写有效"
                        + interruptionSummary
                )
            }

            if verifyTools {
                await provider.disconnect()
                stage = "工具会话握手"
                try await provider.prepare(configuration: RealtimeSessionConfiguration(
                    systemInstruction: "只用简短自然中文回答。实时天气必须使用内建搜索；询问当前时间必须调用 get_current_local_time，不得自行估算。",
                    voiceId: CuratedVoice.maleA.rawValue,
                    model: "gemini-3.1-flash-live-preview",
                    builtInTools: verifySearch ? [.webSearch] : [],
                    functionTools: verifyFunction
                        ? RealtimeToolExecutor.v1FunctionDefinitions
                        : []
                ))
                try await withTimeout(seconds: 20, stage: "工具会话握手") {
                    try await provider.connect(resumeToken: nil)
                }

                if verifySearch {
                    try await provider.send(
                        contextUpdate: "必须使用实时搜索，告诉我今天深圳天气大概怎么样。只说两句。"
                    )
                    stage = "Search grounding"
                    let searchTurn = try await observeCompletedTurn(
                        provider.events,
                        timeoutSeconds: 45
                    )
                    try validate(searchTurn)
                    guard searchTurn.groundingQueryCount > 0
                            || searchTurn.groundingSourceCount > 0 else {
                        throw SmokeTestError.groundingNotObserved
                    }
                }

                if verifyFunction {
                    try await provider.send(
                        contextUpdate: "请调用时间函数告诉我伦敦现在几点，只说时间。"
                    )
                    stage = "Function Calling"
                    let functionTurn = try await observeFunctionTurn(
                        provider: provider,
                        timeoutSeconds: 30
                    )
                    try validate(functionTurn)
                    guard functionTurn.functionCallObserved else {
                        throw SmokeTestError.functionCallNotObserved
                    }
                }
                let verifiedTools = [
                    verifySearch ? "Search grounding" : nil,
                    verifyFunction ? "当前时间 Function Calling" : nil,
                ].compactMap { $0 }
                summaries.append("工具能力：" + verifiedTools.joined(separator: " 与 ") + "均返回有效语音")
            }
            await provider.disconnect()
            print("PASS: Gemini Live " + summaries.joined(separator: "；") + "。")
        } catch {
            print("FAIL [\(stage)]: \(diagnosticDescription(for: error))")
            Foundation.exit(1)
        }
    }

    private static func diagnosticDescription(for error: Error) -> String {
        let raw: String
        if case let AppError.voice(.connectionFailed(detail)) = error {
            raw = detail
        } else {
            raw = error.localizedDescription
        }
        return ["GEMINI_API_KEY", "GEMINI_EPHEMERAL_TOKEN"].reduce(raw) { result, name in
            guard let credential = ProcessInfo.processInfo.environment[name],
                  !credential.isEmpty else { return result }
            return result.replacingOccurrences(of: credential, with: "<redacted>")
        }
    }

    @MainActor
    private static func withTimeout(
        seconds: Int,
        stage: String,
        operation: @escaping @MainActor @Sendable () async throws -> Void
    ) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                throw SmokeTestError.timeout(stage)
            }
            _ = try await group.next()
            group.cancelAll()
        }
    }

    private static func validate(_ observation: TurnObservation) throws {
        // 24 kHz / 16-bit / mono 下 2,400 字节约为 50 ms。首帧偶尔只有
        // 2 字节，因此必须累计到一次完整 turn，而不能把任意单帧当成成功。
        guard observation.audioBytes >= 2_400,
              observation.audioFrames >= 2 else {
            throw SmokeTestError.emptyAudio
        }
        guard !observation.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SmokeTestError.missingTranscript
        }
    }

    private static func observeCompletedTurn(
        _ events: AsyncStream<RealtimeVoiceEvent>,
        timeoutSeconds: Int
    ) async throws -> TurnObservation {
        try await withThrowingTaskGroup(of: TurnObservation.self) { group in
            group.addTask {
                var observation = TurnObservation()
                for await event in events {
                    switch event {
                    case let .audio(frame):
                        guard frame.sampleRate == 24_000,
                              frame.channelCount == 1 else {
                            throw SmokeTestError.provider("返回音频格式不是 24 kHz 单声道 PCM。")
                        }
                        observation.audioBytes += frame.pcmData.count
                        observation.audioFrames += 1
                    case let .outputTranscript(text, _):
                        observation.transcript += text
                    case let .sessionResumeToken(token):
                        observation.resumeToken = token
                    case let .grounding(evidence):
                        observation.groundingQueryCount += evidence.queryCount
                        observation.groundingSourceCount += evidence.sourceCount
                    case .turnComplete:
                        return observation
                    case let .failed(message):
                        throw SmokeTestError.provider(message)
                    default:
                        continue
                    }
                }
                throw SmokeTestError.emptyAudio
            }
            group.addTask {
                try await Task.sleep(for: .seconds(timeoutSeconds))
                throw SmokeTestError.timeout("音频响应")
            }
            let result = try await group.next() ?? TurnObservation()
            group.cancelAll()
            return result
        }
    }

    @MainActor
    private static func observeFunctionTurn(
        provider: any RealtimeVoiceProvider,
        timeoutSeconds: Int
    ) async throws -> TurnObservation {
        try await withThrowingTaskGroup(of: TurnObservation.self) { group in
            group.addTask {
                try await waitForFunctionTurn(provider: provider)
            }
            group.addTask {
                try await Task.sleep(for: .seconds(timeoutSeconds))
                throw SmokeTestError.timeout("Function Calling")
            }
            let result = try await group.next() ?? TurnObservation()
            group.cancelAll()
            return result
        }
    }

    @MainActor
    private static func waitForFunctionTurn(
        provider: any RealtimeVoiceProvider
    ) async throws -> TurnObservation {
        var observation = TurnObservation()
        let executor = RealtimeToolExecutor()
        for await event in provider.events {
            switch event {
            case let .toolCall(call):
                guard call.name == RealtimeToolExecutor.currentLocalTimeName else {
                    throw SmokeTestError.provider("返回了 V1 未声明的函数。")
                }
                guard case let .string(identifier) = call.arguments["timeZone"],
                      identifier == "Europe/London" else {
                    throw SmokeTestError.provider("伦敦时间函数缺少有效的 Europe/London 时区。")
                }
                observation.functionCallObserved = true
                try await provider.send(toolResponse: executor.execute(call))
            case let .audio(frame):
                guard frame.sampleRate == 24_000, frame.channelCount == 1 else {
                    throw SmokeTestError.provider("返回音频格式不是 24 kHz 单声道 PCM。")
                }
                observation.audioBytes += frame.pcmData.count
                observation.audioFrames += 1
            case let .outputTranscript(text, _):
                observation.transcript += text
            case let .grounding(evidence):
                observation.groundingQueryCount += evidence.queryCount
                observation.groundingSourceCount += evidence.sourceCount
            case .turnComplete:
                return observation
            case let .failed(message):
                throw SmokeTestError.provider(message)
            default:
                continue
            }
        }
        throw SmokeTestError.functionCallNotObserved
    }

    private static func waitForResumeToken(
        _ events: AsyncStream<RealtimeVoiceEvent>,
        timeoutSeconds: Int
    ) async throws -> String {
        try await withThrowingTaskGroup(of: String.self) { group in
            group.addTask {
                for await event in events {
                    switch event {
                    case let .sessionResumeToken(token):
                        return token
                    case let .failed(message):
                        throw SmokeTestError.provider(message)
                    default:
                        continue
                    }
                }
                throw SmokeTestError.missingResumeToken
            }
            group.addTask {
                try await Task.sleep(for: .seconds(timeoutSeconds))
                throw SmokeTestError.timeout("Session Resumption handle")
            }
            let result = try await group.next()
            group.cancelAll()
            guard let result else { throw SmokeTestError.missingResumeToken }
            return result
        }
    }

    @MainActor
    private static func observeInterruption(
        provider: any RealtimeVoiceProvider,
        userSpeechPCM: Data,
        timeoutSeconds: Int
    ) async throws -> Int64 {
        try await withThrowingTaskGroup(of: Int64.self) { group in
            group.addTask {
                try await waitForInterruption(
                    provider: provider,
                    userSpeechPCM: userSpeechPCM
                )
            }
            group.addTask {
                try await Task.sleep(for: .seconds(timeoutSeconds))
                throw SmokeTestError.timeout("用户打断")
            }
            let result = try await group.next() ?? 0
            group.cancelAll()
            return result
        }
    }

    @MainActor
    private static func waitForInterruption(
        provider: any RealtimeVoiceProvider,
        userSpeechPCM: Data
    ) async throws -> Int64 {
        var inputTask: Task<Void, Never>?
        var inputStartedAt: ContinuousClock.Instant?
        defer { inputTask?.cancel() }

        for await event in provider.events {
            switch event {
            case .audio where inputTask == nil:
                inputStartedAt = .now
                inputTask = Task { @MainActor in
                    // 20 ms: 16,000 samples/s * 2 bytes/sample * 0.02 s.
                    let chunkSize = 640
                    var offset = 0
                    while offset < userSpeechPCM.count, !Task.isCancelled {
                        let end = min(offset + chunkSize, userSpeechPCM.count)
                        do {
                            try await provider.send(audioFrame: AudioFrame(
                                pcmData: userSpeechPCM.subdata(in: offset..<end),
                                sampleRate: 16_000,
                                channelCount: 1
                            ))
                        } catch {
                            return
                        }
                        offset = end
                        try? await Task.sleep(for: .milliseconds(20))
                    }
                }
            case .interrupted:
                guard let inputStartedAt else {
                    throw SmokeTestError.interruptionNotObserved
                }
                let elapsed = inputStartedAt.duration(to: .now).components
                return elapsed.seconds * 1_000
                    + Int64(elapsed.attoseconds / 1_000_000_000_000_000)
            case let .failed(message):
                throw SmokeTestError.provider(message)
            default:
                continue
            }
        }
        throw SmokeTestError.interruptionNotObserved
    }

    private static func readPCMData(fromWAVAt path: String) throws -> Data {
        let wav = try Data(contentsOf: URL(fileURLWithPath: path))
        guard wav.count >= 12,
              String(data: wav[0..<4], encoding: .ascii) == "RIFF",
              String(data: wav[8..<12], encoding: .ascii) == "WAVE" else {
            throw SmokeTestError.invalidInterruptionFixture
        }

        var offset = 12
        var hasExpectedFormat = false
        while offset + 8 <= wav.count {
            let identifier = String(data: wav[offset..<(offset + 4)], encoding: .ascii)
            let sizeOffset = offset + 4
            let chunkSize = Int(wav[sizeOffset])
                | (Int(wav[sizeOffset + 1]) << 8)
                | (Int(wav[sizeOffset + 2]) << 16)
                | (Int(wav[sizeOffset + 3]) << 24)
            let payloadStart = offset + 8
            let payloadEnd = payloadStart + chunkSize
            guard payloadEnd <= wav.count else {
                throw SmokeTestError.invalidInterruptionFixture
            }
            if identifier == "fmt ", chunkSize >= 16 {
                let audioFormat = Int(wav[payloadStart])
                    | (Int(wav[payloadStart + 1]) << 8)
                let channels = Int(wav[payloadStart + 2])
                    | (Int(wav[payloadStart + 3]) << 8)
                let sampleRate = Int(wav[payloadStart + 4])
                    | (Int(wav[payloadStart + 5]) << 8)
                    | (Int(wav[payloadStart + 6]) << 16)
                    | (Int(wav[payloadStart + 7]) << 24)
                let bitsPerSample = Int(wav[payloadStart + 14])
                    | (Int(wav[payloadStart + 15]) << 8)
                hasExpectedFormat = audioFormat == 1
                    && channels == 1
                    && sampleRate == 16_000
                    && bitsPerSample == 16
            }
            if identifier == "data", hasExpectedFormat, chunkSize >= 640 {
                return wav.subdata(in: payloadStart..<payloadEnd)
            }
            offset = payloadEnd + (chunkSize.isMultiple(of: 2) ? 0 : 1)
        }
        throw SmokeTestError.invalidInterruptionFixture
    }
}
