import Foundation

public enum ConfigurationError: LocalizedError, Equatable, Sendable {
    case missingRealtimeVoiceAPIKey

    public var errorDescription: String? {
        switch self {
        case .missingRealtimeVoiceAPIKey:
            "实时语音服务尚未配置，请联系测试负责人。"
        }
    }
}

public enum VoiceProviderError: LocalizedError, Equatable, Sendable {
    case notPrepared
    case providerNotImplemented
    case connectionFailed(String)
    case invalidServerMessage

    public var errorDescription: String? {
        switch self {
        case .notPrepared:
            "实时语音会话尚未准备。"
        case .providerNotImplemented:
            "实时语音 Provider 将在 P3 接入。"
        case .connectionFailed:
            "实时语音连接失败，请检查网络后重试。"
        case .invalidServerMessage:
            "实时语音服务返回了无法识别的数据。"
        }
    }
}

public enum AudioEngineError: LocalizedError, Equatable, Sendable {
    case microphonePermissionDenied
    case invalidFormat
    case engineStartFailed(String)
    case conversionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .microphonePermissionDenied: "需要麦克风权限才能拨打电话。"
        case .invalidFormat: "无法初始化实时电话音频格式。"
        case let .engineStartFailed(message): "电话音频启动失败：\(message)"
        case let .conversionFailed(message): "电话音频转换失败：\(message)"
        }
    }
}

public enum PersistenceError: LocalizedError, Equatable, Sendable {
    case initializationFailed(String)

    public var errorDescription: String? {
        switch self {
        case let .initializationFailed(message):
            "本地数据初始化失败：\(message)"
        }
    }
}

public enum AppError: LocalizedError, Equatable, Sendable {
    case configuration(ConfigurationError)
    case voice(VoiceProviderError)
    case audio(AudioEngineError)
    case persistence(PersistenceError)

    public var errorDescription: String? {
        switch self {
        case let .configuration(error): error.errorDescription
        case let .voice(error): error.errorDescription
        case let .audio(error): error.errorDescription
        case let .persistence(error): error.errorDescription
        }
    }
}
