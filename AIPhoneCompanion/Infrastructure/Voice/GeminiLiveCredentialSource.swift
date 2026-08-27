import Foundation

enum GeminiLiveCredential: Equatable {
    case apiKey(String)
    case ephemeralToken(String)
}

@MainActor
protocol GeminiLiveCredentialSource: AnyObject {
    var isConfigured: Bool { get }
    func credentialForNewSession() async throws -> GeminiLiveCredential
}

enum GeminiTokenBrokerError: LocalizedError, Equatable {
    case insecureEndpoint
    case appAttestUnavailable
    case appAttestFailed
    case invalidChallenge
    case redirectedEndpoint
    case responseMayBeCached
    case productionBrokerRequired
    case invalidResponse
    case rejected(statusCode: Int)
    case tokenExpiresTooSoon
    case newSessionWindowTooShort

    var errorDescription: String? {
        switch self {
        case .insecureEndpoint:
            "短期凭据服务必须使用 HTTPS。"
        case .appAttestUnavailable:
            "当前设备无法验证 App 完整性，不能获取实时语音凭据。"
        case .appAttestFailed:
            "App 完整性验证失败，不能获取实时语音凭据。"
        case .invalidChallenge:
            "短期凭据服务返回了无效的设备验证挑战。"
        case .redirectedEndpoint:
            "短期凭据服务尝试跳转到未授权地址。"
        case .responseMayBeCached:
            "短期凭据服务响应未禁止缓存。"
        case .productionBrokerRequired:
            "发布版本必须通过安全的短期凭据服务连接实时语音。"
        case .invalidResponse:
            "短期凭据服务返回了无效响应。"
        case let .rejected(statusCode):
            "短期凭据服务暂时不可用（HTTP \(statusCode)）。"
        case .tokenExpiresTooSoon:
            "短期凭据有效期不足以完成一小时通话。"
        case .newSessionWindowTooShort:
            "短期凭据的新会话窗口已经过期或即将过期。"
        }
    }
}

@MainActor
protocol GeminiTokenBrokerTransport: AnyObject {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

final class RejectingTokenBrokerRedirectDelegate:
    NSObject,
    URLSessionTaskDelegate,
    @unchecked Sendable
{
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

extension HTTPURLResponse {
    var tokenBrokerForbidsStorage: Bool {
        value(forHTTPHeaderField: "Cache-Control")?
            .lowercased()
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .contains("no-store") == true
    }
}

@MainActor
private final class URLSessionGeminiTokenBrokerTransport: GeminiTokenBrokerTransport {
    private let session: URLSession
    private let redirectDelegate: RejectingTokenBrokerRedirectDelegate

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        let redirectDelegate = RejectingTokenBrokerRedirectDelegate()
        self.redirectDelegate = redirectDelegate
        session = URLSession(
            configuration: configuration,
            delegate: redirectDelegate,
            delegateQueue: nil
        )
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw GeminiTokenBrokerError.invalidResponse
        }
        return (data, response)
    }
}

@MainActor
final class GeminiEphemeralTokenBrokerClient {
    private struct Response: Decodable {
        let token: String?
        let name: String?
        let expireTime: String?
        let newSessionExpireTime: String?
    }

    private let endpoint: URL
    private let model: String
    private let transport: any GeminiTokenBrokerTransport
    private let authorizer: any GeminiTokenBrokerAuthorizer
    private let now: @Sendable () -> Date

    init(
        endpoint: URL,
        model: String,
        transport: (any GeminiTokenBrokerTransport)? = nil,
        authorizer: (any GeminiTokenBrokerAuthorizer)? = nil,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.endpoint = endpoint
        self.model = model
        self.transport = transport ?? URLSessionGeminiTokenBrokerTransport()
        self.authorizer = authorizer ?? AppAttestGeminiTokenBrokerAuthorizer(now: now)
        self.now = now
    }

    func fetchToken() async throws -> String {
        guard endpoint.scheme?.lowercased() == "https",
              endpoint.host != nil,
              endpoint.user == nil,
              endpoint.password == nil,
              endpoint.query == nil,
              endpoint.fragment == nil else {
            throw GeminiTokenBrokerError.insecureEndpoint
        }
        let tokenRequest = GeminiEphemeralTokenRequest(model: model)
        var request = AppAttestGeminiTokenBrokerAuthorizer.request(to: endpoint)
        request.httpBody = try await authorizer.authorizedBody(
            for: tokenRequest,
            endpoint: endpoint,
            transport: transport
        )

        let (data, response) = try await transport.data(for: request)
        guard (200 ..< 300).contains(response.statusCode) else {
            throw GeminiTokenBrokerError.rejected(statusCode: response.statusCode)
        }
        guard response.url == endpoint else {
            throw GeminiTokenBrokerError.redirectedEndpoint
        }
        guard response.tokenBrokerForbidsStorage else {
            throw GeminiTokenBrokerError.responseMayBeCached
        }
        let payload = try JSONDecoder().decode(Response.self, from: data)
        let token = (payload.token ?? payload.name)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let token, token.count >= 16, token.count <= 8_192,
              let expireTime = Self.date(from: payload.expireTime),
              let newSessionExpireTime = Self.date(from: payload.newSessionExpireTime) else {
            throw GeminiTokenBrokerError.invalidResponse
        }

        let current = now()
        guard expireTime.timeIntervalSince(current) >= 4_500 else {
            throw GeminiTokenBrokerError.tokenExpiresTooSoon
        }
        guard newSessionExpireTime.timeIntervalSince(current) >= 15 else {
            throw GeminiTokenBrokerError.newSessionWindowTooShort
        }
        return token
    }

    private static func date(from value: String?) -> Date? {
        guard let value else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }
}

enum StaticRealtimeCredentialPolicy: Sendable {
    case developmentAllowed
    case brokerRequired

    static var buildDefault: Self {
        #if DEBUG
        .developmentAllowed
        #else
        .brokerRequired
        #endif
    }
}

@MainActor
final class ConfigurationGeminiLiveCredentialSource: GeminiLiveCredentialSource {
    private let configuration: AppConfiguration
    private let brokerTransport: (any GeminiTokenBrokerTransport)?
    private let brokerAuthorizer: (any GeminiTokenBrokerAuthorizer)?
    private let staticCredentialPolicy: StaticRealtimeCredentialPolicy

    init(
        configuration: AppConfiguration,
        brokerTransport: (any GeminiTokenBrokerTransport)? = nil,
        brokerAuthorizer: (any GeminiTokenBrokerAuthorizer)? = nil,
        staticCredentialPolicy: StaticRealtimeCredentialPolicy = .buildDefault
    ) {
        self.configuration = configuration
        self.brokerTransport = brokerTransport
        self.brokerAuthorizer = brokerAuthorizer
        self.staticCredentialPolicy = staticCredentialPolicy
    }

    var isConfigured: Bool {
        configuration.realtimeVoiceTokenBrokerURL != nil
            || (staticCredentialPolicy == .developmentAllowed
                && (configuration.realtimeVoiceEphemeralToken != nil
                    || configuration.realtimeVoiceAPIKey != nil))
    }

    func credentialForNewSession() async throws -> GeminiLiveCredential {
        if let endpoint = configuration.realtimeVoiceTokenBrokerURL {
            let client = GeminiEphemeralTokenBrokerClient(
                endpoint: endpoint,
                model: configuration.realtimeVoiceModel,
                transport: brokerTransport,
                authorizer: brokerAuthorizer
            )
            return .ephemeralToken(try await client.fetchToken())
        }
        guard staticCredentialPolicy == .developmentAllowed else {
            throw GeminiTokenBrokerError.productionBrokerRequired
        }
        if let token = configuration.realtimeVoiceEphemeralToken {
            return .ephemeralToken(token)
        }
        if let key = configuration.realtimeVoiceAPIKey {
            return .apiKey(key)
        }
        throw AppError.configuration(.missingRealtimeVoiceAPIKey)
    }
}
