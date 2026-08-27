import Foundation
import Testing
@testable import AIPhoneCompanionCore

@MainActor
private final class MockTokenBrokerTransport: GeminiTokenBrokerTransport {
    struct Stub {
        let data: Data
        let statusCode: Int
        let cacheControl: String
        let responseURL: URL?

        init(
            data: Data,
            statusCode: Int,
            cacheControl: String = "no-store",
            responseURL: URL? = nil
        ) {
            self.data = data
            self.statusCode = statusCode
            self.cacheControl = cacheControl
            self.responseURL = responseURL
        }
    }

    private var stubs: [Stub]
    private(set) var requests: [URLRequest] = []

    var request: URLRequest? { requests.last }

    init(data: Data, statusCode: Int = 200) {
        stubs = [Stub(data: data, statusCode: statusCode)]
    }

    init(stubs: [Stub]) {
        self.stubs = stubs
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        guard !stubs.isEmpty else {
            throw GeminiTokenBrokerError.invalidResponse
        }
        let stub = stubs.removeFirst()
        let response = try #require(HTTPURLResponse(
            url: stub.responseURL ?? request.url!,
            statusCode: stub.statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Cache-Control": stub.cacheControl]
        ))
        return (stub.data, response)
    }
}

@MainActor
private final class MockTokenBrokerAuthorizer: GeminiTokenBrokerAuthorizer {
    func authorizedBody(
        for request: GeminiEphemeralTokenRequest,
        endpoint: URL,
        transport: any GeminiTokenBrokerTransport
    ) async throws -> Data {
        try JSONEncoder().encode(request)
    }
}

@MainActor
private final class MockAppAttestService: AppAttestServicing {
    var isSupported: Bool
    var generatedKeyID = "generated-key-id"
    var attestation = Data("attestation-object".utf8)
    var assertion = Data("assertion-object".utf8)
    var generateKeyFails = false
    var attestationFails = false
    var assertionFails = false
    private(set) var generateKeyCount = 0
    private(set) var attestationHashes: [Data] = []
    private(set) var assertionHashes: [Data] = []

    init(isSupported: Bool = true) {
        self.isSupported = isSupported
    }

    func generateKey() async throws -> String {
        generateKeyCount += 1
        if generateKeyFails { throw MockAppAttestFailure.expected }
        return generatedKeyID
    }

    func attestKey(_ keyID: String, clientDataHash: Data) async throws -> Data {
        attestationHashes.append(clientDataHash)
        if attestationFails { throw MockAppAttestFailure.expected }
        return attestation
    }

    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws -> Data {
        assertionHashes.append(clientDataHash)
        if assertionFails { throw MockAppAttestFailure.expected }
        return assertion
    }
}

private enum MockAppAttestFailure: Error {
    case expected
}

@MainActor
private final class MockAppAttestKeyStore: AppAttestKeyStoring {
    var keyID: String?

    init(keyID: String? = nil) {
        self.keyID = keyID
    }

    func loadKeyID() -> String? { keyID }
    func saveKeyID(_ keyID: String) { self.keyID = keyID }
    func clearKeyID() { keyID = nil }
}

@MainActor
private final class MockCredentialSource: GeminiLiveCredentialSource {
    var isConfigured = true
    var credentials: [GeminiLiveCredential]
    private(set) var requestCount = 0

    init(credentials: [GeminiLiveCredential]) {
        self.credentials = credentials
    }

    func credentialForNewSession() async throws -> GeminiLiveCredential {
        defer { requestCount += 1 }
        return credentials[min(requestCount, credentials.count - 1)]
    }
}

@MainActor
private final class PerConnectionSetupTransport: GeminiLiveTransport {
    private var setupPending = false
    private(set) var connectedURLs: [URL] = []
    private(set) var sent: [String] = []

    func connect(to url: URL) async throws {
        connectedURLs.append(url)
        setupPending = true
    }

    func send(_ text: String) async throws {
        sent.append(text)
    }

    func receive() async throws -> String {
        if setupPending {
            setupPending = false
            return "{\"setupComplete\":{}}"
        }
        try await Task.sleep(for: .seconds(60))
        throw CancellationError()
    }

    func disconnect() async {}
}

struct GeminiLiveCredentialSourceTests {
    private let sessionConfiguration = RealtimeSessionConfiguration(
        systemInstruction: "这是一通电话。",
        voiceId: CuratedVoice.maleA.rawValue,
        model: "gemini-3.1-flash-live-preview"
    )

    @Test("Token broker requests a constrained per-call credential without caching it")
    @MainActor
    func brokerRequest() async throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let clientData = Data("one-time-server-challenge-and-request".utf8)
        let challenge = try JSONSerialization.data(withJSONObject: [
            "challengeId": "challenge-123",
            "clientData": clientData.base64EncodedString(),
            "mode": "attestation",
            "expiresAt": Self.iso(now.addingTimeInterval(60))
        ])
        let tokenPayload = try JSONSerialization.data(withJSONObject: [
            "name": "auth_tokens/test-token",
            "expireTime": Self.iso(now.addingTimeInterval(4_800)),
            "newSessionExpireTime": Self.iso(now.addingTimeInterval(60))
        ])
        let transport = MockTokenBrokerTransport(stubs: [
            .init(data: challenge, statusCode: 200),
            .init(data: tokenPayload, statusCode: 200)
        ])
        let service = MockAppAttestService()
        let keyStore = MockAppAttestKeyStore()
        let authorizer = AppAttestGeminiTokenBrokerAuthorizer(
            service: service,
            keyStore: keyStore,
            now: { now }
        )
        let client = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: transport,
            authorizer: authorizer,
            now: { now }
        )

        #expect(try await client.fetchToken() == "auth_tokens/test-token")
        #expect(transport.requests.count == 2)
        for request in transport.requests {
            #expect(request.httpMethod == "POST")
            #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
            #expect(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
        }

        let challengeBody = try #require(transport.requests[0].httpBody)
        let challengeObject = try #require(
            JSONSerialization.jsonObject(with: challengeBody) as? [String: Any]
        )
        #expect(challengeObject["operation"] as? String == "challenge")
        #expect(challengeObject["keyId"] as? String == service.generatedKeyID)

        let authorizeBody = try #require(transport.requests[1].httpBody)
        let authorizeObject = try #require(
            JSONSerialization.jsonObject(with: authorizeBody) as? [String: Any]
        )
        let requestedConstraints = try #require(authorizeObject["request"] as? [String: Any])
        #expect(authorizeObject["operation"] as? String == "authorize")
        #expect(authorizeObject["challengeId"] as? String == "challenge-123")
        #expect(authorizeObject["clientData"] as? String == clientData.base64EncodedString())
        #expect(authorizeObject["attestationObject"] as? String
            == service.attestation.base64EncodedString())
        #expect(authorizeObject["assertion"] == nil)
        #expect(requestedConstraints["model"] as? String == "gemini-3.1-flash-live-preview")
        #expect(requestedConstraints["minimumLifetimeSeconds"] as? Int == 4_500)
        #expect(requestedConstraints["sessionResumption"] as? Bool == true)
        #expect(service.generateKeyCount == 1)
        #expect(service.attestationHashes.map(\.count) == [32])
        #expect(keyStore.keyID == service.generatedKeyID)
    }

    @Test("Registered App Attest keys use an assertion for each token request")
    @MainActor
    func brokerAssertion() async throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let challenge = try JSONSerialization.data(withJSONObject: [
            "challengeId": "challenge-assertion",
            "clientData": Data("fresh-assertion-client-data".utf8).base64EncodedString(),
            "mode": "assertion",
            "expiresAt": Self.iso(now.addingTimeInterval(60))
        ])
        let tokenPayload = try JSONSerialization.data(withJSONObject: [
            "token": "registered-device-token",
            "expireTime": Self.iso(now.addingTimeInterval(4_800)),
            "newSessionExpireTime": Self.iso(now.addingTimeInterval(60))
        ])
        let transport = MockTokenBrokerTransport(stubs: [
            .init(data: challenge, statusCode: 200),
            .init(data: tokenPayload, statusCode: 200)
        ])
        let service = MockAppAttestService()
        let authorizer = AppAttestGeminiTokenBrokerAuthorizer(
            service: service,
            keyStore: MockAppAttestKeyStore(keyID: "registered-key-id"),
            now: { now }
        )
        let client = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: transport,
            authorizer: authorizer,
            now: { now }
        )

        #expect(try await client.fetchToken() == "registered-device-token")
        let body = try #require(transport.requests.last?.httpBody)
        let object = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(object["assertion"] as? String == service.assertion.base64EncodedString())
        #expect(object["attestationObject"] == nil)
        #expect(service.generateKeyCount == 0)
        #expect(service.assertionHashes.map(\.count) == [32])
    }

    @Test("A broker that no longer recognizes a persisted key rotates it once")
    @MainActor
    func brokerRotatesDesynchronizedKey() async throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        func challenge(_ id: String) throws -> Data {
            try JSONSerialization.data(withJSONObject: [
                "challengeId": id,
                "clientData": Data("replacement-key-client-data".utf8).base64EncodedString(),
                "mode": "attestation",
                "expiresAt": Self.iso(now.addingTimeInterval(60))
            ])
        }
        let tokenPayload = try JSONSerialization.data(withJSONObject: [
            "token": "replacement-key-token",
            "expireTime": Self.iso(now.addingTimeInterval(4_800)),
            "newSessionExpireTime": Self.iso(now.addingTimeInterval(60))
        ])
        let transport = MockTokenBrokerTransport(stubs: [
            .init(data: try challenge("challenge-old-key"), statusCode: 200),
            .init(data: try challenge("challenge-new-key"), statusCode: 200),
            .init(data: tokenPayload, statusCode: 200)
        ])
        let service = MockAppAttestService()
        service.generatedKeyID = "replacement-key-id"
        let keyStore = MockAppAttestKeyStore(keyID: "stale-key-id")
        let authorizer = AppAttestGeminiTokenBrokerAuthorizer(
            service: service,
            keyStore: keyStore,
            now: { now }
        )
        let client = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: transport,
            authorizer: authorizer,
            now: { now }
        )

        #expect(try await client.fetchToken() == "replacement-key-token")
        #expect(transport.requests.count == 3)
        let firstBody = try #require(transport.requests[0].httpBody)
        let secondBody = try #require(transport.requests[1].httpBody)
        let first = try #require(JSONSerialization.jsonObject(
            with: firstBody
        ) as? [String: Any])
        let second = try #require(JSONSerialization.jsonObject(
            with: secondBody
        ) as? [String: Any])
        #expect(first["keyId"] as? String == "stale-key-id")
        #expect(second["keyId"] as? String == "replacement-key-id")
        #expect(service.generateKeyCount == 1)
        #expect(service.attestationHashes.count == 1)
        #expect(keyStore.keyID == "replacement-key-id")
    }

    @Test("Token broker rejects insecure endpoints and credentials too short for V1")
    @MainActor
    func brokerSafetyChecks() async throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let shortPayload = try JSONSerialization.data(withJSONObject: [
            "token": "short-lived-test-token",
            "expireTime": Self.iso(now.addingTimeInterval(1_800)),
            "newSessionExpireTime": Self.iso(now.addingTimeInterval(60))
        ])
        let transport = MockTokenBrokerTransport(data: shortPayload)

        let insecure = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "http://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: transport,
            authorizer: MockTokenBrokerAuthorizer(),
            now: { now }
        )
        await #expect(throws: GeminiTokenBrokerError.insecureEndpoint) {
            try await insecure.fetchToken()
        }

        let tooShort = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: transport,
            authorizer: MockTokenBrokerAuthorizer(),
            now: { now }
        )
        await #expect(throws: GeminiTokenBrokerError.tokenExpiresTooSoon) {
            try await tooShort.fetchToken()
        }

        let cacheableTransport = MockTokenBrokerTransport(stubs: [
            .init(data: shortPayload, statusCode: 200, cacheControl: "max-age=60")
        ])
        let cacheable = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: cacheableTransport,
            authorizer: MockTokenBrokerAuthorizer(),
            now: { now }
        )
        await #expect(throws: GeminiTokenBrokerError.responseMayBeCached) {
            try await cacheable.fetchToken()
        }

        let redirectedTransport = MockTokenBrokerTransport(stubs: [
            .init(
                data: shortPayload,
                statusCode: 200,
                responseURL: URL(string: "https://attacker.example.test/realtime")!
            )
        ])
        let redirected = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: redirectedTransport,
            authorizer: MockTokenBrokerAuthorizer(),
            now: { now }
        )
        await #expect(throws: GeminiTokenBrokerError.redirectedEndpoint) {
            try await redirected.fetchToken()
        }

        let delegate = RejectingTokenBrokerRedirectDelegate()
        let redirectResponse = try #require(HTTPURLResponse(
            url: URL(string: "https://tokens.example.test/realtime")!,
            statusCode: 307,
            httpVersion: "HTTP/1.1",
            headerFields: ["Location": "https://attacker.example.test/realtime"]
        ))
        let redirectedRequest = URLRequest(
            url: URL(string: "https://attacker.example.test/realtime")!
        )
        let task = URLSession.shared.dataTask(
            with: URL(string: "https://tokens.example.test/realtime")!
        )
        var delegateResult: URLRequest? = redirectedRequest
        delegate.urlSession(
            .shared,
            task: task,
            willPerformHTTPRedirection: redirectResponse,
            newRequest: redirectedRequest
        ) { delegateResult = $0 }
        #expect(delegateResult == nil)
    }

    @Test("A configured broker fails closed instead of falling back to a bundled API key")
    @MainActor
    func brokerFailureDoesNotDowngradeToAPIKey() async throws {
        let transport = MockTokenBrokerTransport(data: Data(), statusCode: 503)
        let source = ConfigurationGeminiLiveCredentialSource(
            configuration: AppConfiguration(
                realtimeVoiceAPIKey: "must-not-be-used",
                realtimeVoiceTokenBrokerURL: URL(
                    string: "https://tokens.example.test/realtime"
                )!
            ),
            brokerTransport: transport,
            brokerAuthorizer: MockTokenBrokerAuthorizer()
        )

        await #expect(throws: GeminiTokenBrokerError.rejected(statusCode: 503)) {
            try await source.credentialForNewSession()
        }
        #expect(transport.request != nil)

        let releaseSource = ConfigurationGeminiLiveCredentialSource(
            configuration: AppConfiguration(
                realtimeVoiceAPIKey: "must-not-ship",
                realtimeVoiceEphemeralToken: "must-not-ship-either"
            ),
            staticCredentialPolicy: .brokerRequired
        )
        #expect(!releaseSource.isConfigured)
        await #expect(throws: GeminiTokenBrokerError.productionBrokerRequired) {
            try await releaseSource.credentialForNewSession()
        }
        #if DEBUG
        #expect(StaticRealtimeCredentialPolicy.buildDefault == .developmentAllowed)
        #else
        #expect(StaticRealtimeCredentialPolicy.buildDefault == .brokerRequired)
        #endif
    }

    @Test("A broker configured on an unsupported device fails closed")
    @MainActor
    func unsupportedAppAttestFailsClosed() async throws {
        let transport = MockTokenBrokerTransport(data: Data())
        let authorizer = AppAttestGeminiTokenBrokerAuthorizer(
            service: MockAppAttestService(isSupported: false),
            keyStore: MockAppAttestKeyStore()
        )
        let client = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: transport,
            authorizer: authorizer
        )

        await #expect(throws: GeminiTokenBrokerError.appAttestUnavailable) {
            try await client.fetchToken()
        }
        #expect(transport.requests.isEmpty)

        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let expiredChallenge = try JSONSerialization.data(withJSONObject: [
            "challengeId": "expired-challenge",
            "clientData": Data("expired-client-data".utf8).base64EncodedString(),
            "mode": "attestation",
            "expiresAt": Self.iso(now.addingTimeInterval(-1))
        ])
        let expiredTransport = MockTokenBrokerTransport(data: expiredChallenge)
        let expiredClient = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: expiredTransport,
            authorizer: AppAttestGeminiTokenBrokerAuthorizer(
                service: MockAppAttestService(),
                keyStore: MockAppAttestKeyStore(),
                now: { now }
            ),
            now: { now }
        )
        await #expect(throws: GeminiTokenBrokerError.invalidChallenge) {
            try await expiredClient.fetchToken()
        }
        #expect(expiredTransport.requests.count == 1)

        let malformedChallenge = try JSONSerialization.data(withJSONObject: [
            "challengeId": "malformed-challenge",
            "clientData": "not-base64!",
            "mode": "attestation",
            "expiresAt": Self.iso(now.addingTimeInterval(60))
        ])
        let malformedTransport = MockTokenBrokerTransport(data: malformedChallenge)
        let malformedClient = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: malformedTransport,
            authorizer: AppAttestGeminiTokenBrokerAuthorizer(
                service: MockAppAttestService(),
                keyStore: MockAppAttestKeyStore(),
                now: { now }
            ),
            now: { now }
        )
        await #expect(throws: GeminiTokenBrokerError.invalidChallenge) {
            try await malformedClient.fetchToken()
        }

        let keyFailureService = MockAppAttestService()
        keyFailureService.generateKeyFails = true
        let keyFailureClient = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: MockTokenBrokerTransport(data: Data()),
            authorizer: AppAttestGeminiTokenBrokerAuthorizer(
                service: keyFailureService,
                keyStore: MockAppAttestKeyStore(),
                now: { now }
            ),
            now: { now }
        )
        await #expect(throws: GeminiTokenBrokerError.appAttestFailed) {
            try await keyFailureClient.fetchToken()
        }

        let assertionChallenge = try JSONSerialization.data(withJSONObject: [
            "challengeId": "assertion-failure",
            "clientData": Data("assertion-failure-client-data".utf8).base64EncodedString(),
            "mode": "assertion",
            "expiresAt": Self.iso(now.addingTimeInterval(60))
        ])
        let attestationChallenge = try JSONSerialization.data(withJSONObject: [
            "challengeId": "attestation-failure",
            "clientData": Data("attestation-failure-client-data".utf8).base64EncodedString(),
            "mode": "attestation",
            "expiresAt": Self.iso(now.addingTimeInterval(60))
        ])
        let proofFailureTransport = MockTokenBrokerTransport(stubs: [
            .init(data: assertionChallenge, statusCode: 200),
            .init(data: attestationChallenge, statusCode: 200)
        ])
        let proofFailureService = MockAppAttestService()
        proofFailureService.assertionFails = true
        proofFailureService.attestationFails = true
        let proofFailureClient = GeminiEphemeralTokenBrokerClient(
            endpoint: URL(string: "https://tokens.example.test/realtime")!,
            model: "gemini-3.1-flash-live-preview",
            transport: proofFailureTransport,
            authorizer: AppAttestGeminiTokenBrokerAuthorizer(
                service: proofFailureService,
                keyStore: MockAppAttestKeyStore(keyID: "registered-key-id"),
                now: { now }
            ),
            now: { now }
        )
        await #expect(throws: GeminiTokenBrokerError.appAttestFailed) {
            try await proofFailureClient.fetchToken()
        }
        #expect(proofFailureTransport.requests.count == 2)
    }

    @Test("Provider fetches one token per new call and reuses it only for resumption")
    @MainActor
    func providerCredentialLifecycle() async throws {
        let source = MockCredentialSource(credentials: [
            .ephemeralToken("call-one-token"),
            .ephemeralToken("call-two-token")
        ])
        let transport = PerConnectionSetupTransport()
        let provider = GeminiLiveProvider(
            configuration: AppConfiguration(realtimeVoiceAPIKey: nil),
            transport: transport,
            setupTimeout: .seconds(1),
            credentialSource: source
        )

        try await provider.prepare(configuration: sessionConfiguration)
        try await provider.connect(resumeToken: nil)
        try await provider.connect(resumeToken: "resume-handle")
        #expect(source.requestCount == 1)
        #expect(transport.connectedURLs[0].absoluteString.contains("call-one-token"))
        #expect(transport.connectedURLs[1].absoluteString.contains("call-one-token"))

        try await provider.prepare(configuration: sessionConfiguration)
        try await provider.connect(resumeToken: nil)
        #expect(source.requestCount == 2)
        #expect(transport.connectedURLs[2].absoluteString.contains("call-two-token"))
        await provider.disconnect()
    }

    private static func iso(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}
