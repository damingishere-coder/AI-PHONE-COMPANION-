import Foundation

public struct AudioFrame: Equatable, Sendable {
    public let pcmData: Data
    public let sampleRate: Int
    public let channelCount: Int

    public init(pcmData: Data, sampleRate: Int, channelCount: Int) {
        self.pcmData = pcmData
        self.sampleRate = sampleRate
        self.channelCount = channelCount
    }
}

public struct RealtimeSessionConfiguration: Equatable, Sendable {
    public let systemInstruction: String
    public let voiceId: String
    public let model: String
    public let builtInTools: Set<RealtimeBuiltInTool>
    public let functionTools: [RealtimeFunctionDefinition]

    public init(
        systemInstruction: String,
        voiceId: String,
        model: String,
        builtInTools: Set<RealtimeBuiltInTool> = [],
        functionTools: [RealtimeFunctionDefinition] = []
    ) {
        self.systemInstruction = systemInstruction
        self.voiceId = voiceId
        self.model = model
        self.builtInTools = builtInTools
        self.functionTools = functionTools
    }
}

public enum RealtimeBuiltInTool: String, Codable, Hashable, Sendable {
    case webSearch
}

public enum RealtimeToolValue: Codable, Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: RealtimeToolValue])
    case array([RealtimeToolValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([String: RealtimeToolValue].self) { self = .object(value) }
        else { self = .array(try container.decode([RealtimeToolValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(value): try container.encode(value)
        case let .number(value): try container.encode(value)
        case let .bool(value): try container.encode(value)
        case let .object(value): try container.encode(value)
        case let .array(value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

public struct RealtimeFunctionParameter: Codable, Equatable, Sendable {
    public enum ValueType: String, Codable, Sendable {
        case string
    }

    public let type: ValueType
    public let description: String

    public init(type: ValueType, description: String) {
        self.type = type
        self.description = description
    }
}

public struct RealtimeFunctionDefinition: Codable, Equatable, Sendable {
    public let name: String
    public let description: String
    public let parameters: [String: RealtimeFunctionParameter]
    public let requiredParameters: [String]

    public init(
        name: String,
        description: String,
        parameters: [String: RealtimeFunctionParameter],
        requiredParameters: [String] = []
    ) {
        self.name = name
        self.description = description
        self.parameters = parameters
        self.requiredParameters = requiredParameters
    }
}

public struct RealtimeToolCall: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let arguments: [String: RealtimeToolValue]

    public init(id: String, name: String, arguments: [String: RealtimeToolValue]) {
        self.id = id
        self.name = name
        self.arguments = arguments
    }
}

public struct RealtimeToolResponse: Codable, Equatable, Sendable {
    public let callId: String
    public let name: String
    public let response: [String: RealtimeToolValue]

    public init(callId: String, name: String, response: [String: RealtimeToolValue]) {
        self.callId = callId
        self.name = name
        self.response = response
    }
}

public struct RealtimeGroundingEvidence: Equatable, Sendable {
    public let queryCount: Int
    public let sourceCount: Int

    public init(queryCount: Int, sourceCount: Int) {
        self.queryCount = queryCount
        self.sourceCount = sourceCount
    }
}

public enum RealtimeVoiceEvent: Equatable, Sendable {
    case ready
    case inputTranscript(String, isFinal: Bool)
    case outputTranscript(String, isFinal: Bool)
    case turnComplete
    case toolCall(RealtimeToolCall)
    case toolCallCancelled(ids: [String])
    case grounding(RealtimeGroundingEvidence)
    case audio(AudioFrame)
    case interrupted
    case sessionResumeToken(String)
    case connectionEnding(timeLeft: TimeInterval?)
    case disconnected(recoverable: Bool)
    case failed(message: String)
}

@MainActor
public protocol RealtimeVoiceProvider: AnyObject, Sendable {
    var events: AsyncStream<RealtimeVoiceEvent> { get }

    func prepare(configuration: RealtimeSessionConfiguration) async throws
    func connect(resumeToken: String?) async throws
    func send(audioFrame: AudioFrame) async throws
    func send(contextUpdate: String) async throws
    func send(toolResponse: RealtimeToolResponse) async throws
    func interrupt() async
    func disconnect() async
}
