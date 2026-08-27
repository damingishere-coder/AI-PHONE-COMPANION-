import Foundation

enum GeminiLiveWireProtocol {
    static let endpoint = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent"
    static let constrainedEndpoint = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained"

    static func setupMessage(
        configuration: RealtimeSessionConfiguration,
        resumeToken: String?
    ) throws -> String {
        let setup = Setup(
            model: "models/\(configuration.model)",
            generationConfig: GenerationConfig(
                responseModalities: ["AUDIO"],
                speechConfig: SpeechConfig(
                    voiceConfig: VoiceConfig(
                        prebuiltVoiceConfig: PrebuiltVoiceConfig(
                            voiceName: providerVoiceName(for: configuration.voiceId)
                        )
                    )
                )
            ),
            systemInstruction: Content(parts: [TextPart(text: configuration.systemInstruction)]),
            realtimeInputConfig: RealtimeInputConfig(
                activityHandling: "START_OF_ACTIVITY_INTERRUPTS"
            ),
            contextWindowCompression: ContextWindowCompressionConfig(
                slidingWindow: SlidingWindow(targetTokens: "8000"),
                triggerTokens: "25000"
            ),
            sessionResumption: SessionResumptionConfig(handle: resumeToken),
            inputAudioTranscription: EmptyObject(),
            outputAudioTranscription: EmptyObject(),
            tools: tools(for: configuration)
        )
        return try encode(ClientEnvelope(setup: setup))
    }

    static func audioMessage(_ frame: AudioFrame) throws -> String {
        try encode(ClientEnvelope(
            realtimeInput: RealtimeInput(
                audio: Blob(
                    data: frame.pcmData.base64EncodedString(),
                    mimeType: "audio/pcm;rate=\(frame.sampleRate)"
                )
            )
        ))
    }

    static func textMessage(_ text: String) throws -> String {
        try encode(ClientEnvelope(realtimeInput: RealtimeInput(text: text)))
    }

    static func toolResponseMessage(_ response: RealtimeToolResponse) throws -> String {
        try encode(ClientEnvelope(toolResponse: ToolResponseEnvelope(
            functionResponses: [FunctionResponse(
                id: response.callId,
                name: response.name,
                response: response.response
            )]
        )))
    }

    static func decodeServerMessage(_ text: String) throws -> ServerEnvelope {
        guard let data = text.data(using: .utf8) else {
            throw AppError.voice(.invalidServerMessage)
        }
        return try JSONDecoder().decode(ServerEnvelope.self, from: data)
    }

    private static func providerVoiceName(for voiceId: String) -> String {
        switch voiceId {
        case CuratedVoice.femaleA.rawValue: "Kore"
        case CuratedVoice.softA.rawValue: "Achernar"
        default: "Charon"
        }
    }

    private static func tools(for configuration: RealtimeSessionConfiguration) -> [Tool] {
        var tools: [Tool] = []
        if configuration.builtInTools.contains(.webSearch) {
            tools.append(Tool(googleSearch: EmptyObject(), functionDeclarations: nil))
        }
        if !configuration.functionTools.isEmpty {
            tools.append(Tool(
                googleSearch: nil,
                functionDeclarations: configuration.functionTools.map { definition in
                    FunctionDeclaration(
                        name: definition.name,
                        description: definition.description,
                        parameters: FunctionParameters(
                            type: "OBJECT",
                            properties: definition.parameters.mapValues {
                                FunctionParameterSchema(
                                    type: $0.type == .string ? "STRING" : "STRING",
                                    description: $0.description
                                )
                            },
                            required: definition.requiredParameters
                        )
                    )
                }
            ))
        }
        return tools
    }

    private static func encode<T: Encodable>(_ value: T) throws -> String {
        let data = try JSONEncoder().encode(value)
        guard let string = String(data: data, encoding: .utf8) else {
            throw AppError.voice(.invalidServerMessage)
        }
        return string
    }
}

private struct ClientEnvelope: Encodable {
    var setup: Setup?
    var realtimeInput: RealtimeInput?
    var toolResponse: ToolResponseEnvelope?

    init(
        setup: Setup? = nil,
        realtimeInput: RealtimeInput? = nil,
        toolResponse: ToolResponseEnvelope? = nil
    ) {
        self.setup = setup
        self.realtimeInput = realtimeInput
        self.toolResponse = toolResponse
    }
}

private struct Setup: Encodable {
    let model: String
    let generationConfig: GenerationConfig
    let systemInstruction: Content
    let realtimeInputConfig: RealtimeInputConfig
    let contextWindowCompression: ContextWindowCompressionConfig
    let sessionResumption: SessionResumptionConfig
    let inputAudioTranscription: EmptyObject
    let outputAudioTranscription: EmptyObject
    let tools: [Tool]
}

private struct GenerationConfig: Encodable {
    let responseModalities: [String]
    let speechConfig: SpeechConfig
}

private struct SpeechConfig: Encodable { let voiceConfig: VoiceConfig }
private struct VoiceConfig: Encodable { let prebuiltVoiceConfig: PrebuiltVoiceConfig }
private struct PrebuiltVoiceConfig: Encodable { let voiceName: String }
private struct RealtimeInputConfig: Encodable { let activityHandling: String }
private struct ContextWindowCompressionConfig: Encodable {
    let slidingWindow: SlidingWindow
    let triggerTokens: String
}
private struct SlidingWindow: Encodable { let targetTokens: String }
private struct SessionResumptionConfig: Encodable { let handle: String? }
private struct Content: Encodable { let parts: [TextPart] }
private struct TextPart: Encodable { let text: String }
private struct EmptyObject: Codable {}

private struct Tool: Encodable {
    let googleSearch: EmptyObject?
    let functionDeclarations: [FunctionDeclaration]?
}

private struct FunctionDeclaration: Encodable {
    let name: String
    let description: String
    let parameters: FunctionParameters
}

private struct FunctionParameters: Encodable {
    let type: String
    let properties: [String: FunctionParameterSchema]
    let required: [String]
}

private struct FunctionParameterSchema: Encodable {
    let type: String
    let description: String
}

private struct ToolResponseEnvelope: Encodable {
    let functionResponses: [FunctionResponse]
}

private struct FunctionResponse: Encodable {
    let id: String
    let name: String
    let response: [String: RealtimeToolValue]
}

private struct RealtimeInput: Encodable {
    var audio: Blob?
    var text: String?

    init(audio: Blob? = nil, text: String? = nil) {
        self.audio = audio
        self.text = text
    }
}

private struct Blob: Encodable {
    let data: String
    let mimeType: String
}

struct ServerEnvelope: Decodable {
    let setupComplete: EmptyServerObject?
    let serverContent: ServerContent?
    let sessionResumptionUpdate: ServerSessionResumptionUpdate?
    let goAway: ServerGoAway?
    let toolCall: ServerToolCall?
    let toolCallCancellation: ServerToolCallCancellation?
}

struct EmptyServerObject: Decodable {}

struct ServerContent: Decodable {
    let modelTurn: ServerModelTurn?
    let turnComplete: Bool?
    let generationComplete: Bool?
    let interrupted: Bool?
    let inputTranscription: ServerTranscription?
    let outputTranscription: ServerTranscription?
    let groundingMetadata: ServerGroundingMetadata?
}

struct ServerModelTurn: Decodable { let parts: [ServerPart] }
struct ServerPart: Decodable { let inlineData: ServerInlineData? }
struct ServerInlineData: Decodable { let mimeType: String; let data: String }
struct ServerTranscription: Decodable { let text: String }
struct ServerGroundingMetadata: Decodable {
    let webSearchQueries: [String]?
    let groundingChunks: [ServerGroundingChunk]?
}
struct ServerGroundingChunk: Decodable { let web: ServerGroundingWeb? }
struct ServerGroundingWeb: Decodable { let uri: String?; let title: String? }

struct ServerSessionResumptionUpdate: Decodable {
    let newHandle: String?
    let resumable: Bool
}

struct ServerGoAway: Decodable { let timeLeft: String? }
struct ServerToolCall: Decodable { let functionCalls: [ServerFunctionCall] }
struct ServerFunctionCall: Decodable {
    let id: String
    let name: String
    let args: [String: RealtimeToolValue]?
}
struct ServerToolCallCancellation: Decodable { let ids: [String] }
