import CryptoKit
#if canImport(DeviceCheck) && os(iOS)
import DeviceCheck
#endif
import Foundation

struct GeminiEphemeralTokenRequest: Encodable, Equatable, Sendable {
    let purpose = "realtime_voice_call"
    let model: String
    let responseModalities = ["AUDIO"]
    let sessionResumption = true
    let minimumLifetimeSeconds = 4_500
}

@MainActor
protocol GeminiTokenBrokerAuthorizer: AnyObject {
    func authorizedBody(
        for request: GeminiEphemeralTokenRequest,
        endpoint: URL,
        transport: any GeminiTokenBrokerTransport
    ) async throws -> Data
}

@MainActor
protocol AppAttestServicing: AnyObject {
    var isSupported: Bool { get }
    func generateKey() async throws -> String
    func attestKey(_ keyID: String, clientDataHash: Data) async throws -> Data
    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws -> Data
}

@MainActor
protocol AppAttestKeyStoring: AnyObject {
    func loadKeyID() -> String?
    func saveKeyID(_ keyID: String)
    func clearKeyID()
}

@MainActor
final class UserDefaultsAppAttestKeyStore: AppAttestKeyStoring {
    private let defaults: UserDefaults
    private let storageKey: String

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "ai-phone-companion.app-attest-key-id"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    func loadKeyID() -> String? {
        guard let value = defaults.string(forKey: storageKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    func saveKeyID(_ keyID: String) {
        defaults.set(keyID, forKey: storageKey)
    }

    func clearKeyID() {
        defaults.removeObject(forKey: storageKey)
    }
}

#if canImport(DeviceCheck) && os(iOS)
@MainActor
final class SystemAppAttestService: AppAttestServicing {
    private let service = DCAppAttestService.shared

    var isSupported: Bool { service.isSupported }

    func generateKey() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            service.generateKey { keyID, error in
                if let keyID {
                    continuation.resume(returning: keyID)
                } else {
                    continuation.resume(throwing: error ?? GeminiTokenBrokerError.appAttestFailed)
                }
            }
        }
    }

    func attestKey(_ keyID: String, clientDataHash: Data) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            service.attestKey(keyID, clientDataHash: clientDataHash) { object, error in
                if let object {
                    continuation.resume(returning: object)
                } else {
                    continuation.resume(throwing: error ?? GeminiTokenBrokerError.appAttestFailed)
                }
            }
        }
    }

    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            service.generateAssertion(keyID, clientDataHash: clientDataHash) { assertion, error in
                if let assertion {
                    continuation.resume(returning: assertion)
                } else {
                    continuation.resume(throwing: error ?? GeminiTokenBrokerError.appAttestFailed)
                }
            }
        }
    }
}
#else
@MainActor
final class SystemAppAttestService: AppAttestServicing {
    var isSupported: Bool { false }

    func generateKey() async throws -> String {
        throw GeminiTokenBrokerError.appAttestUnavailable
    }

    func attestKey(_ keyID: String, clientDataHash: Data) async throws -> Data {
        throw GeminiTokenBrokerError.appAttestUnavailable
    }

    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws -> Data {
        throw GeminiTokenBrokerError.appAttestUnavailable
    }
}
#endif

@MainActor
final class AppAttestGeminiTokenBrokerAuthorizer: GeminiTokenBrokerAuthorizer {
    private enum Mode: String, Decodable {
        case attestation
        case assertion
    }

    private struct ChallengeRequest: Encodable {
        let operation = "challenge"
        let keyId: String
        let request: GeminiEphemeralTokenRequest
    }

    private struct ChallengeResponse: Decodable {
        let challengeId: String
        let clientData: String
        let mode: Mode
        let expiresAt: String
    }

    private struct AuthorizationRequest: Encodable {
        let operation = "authorize"
        let keyId: String
        let challengeId: String
        let clientData: String
        let attestationObject: String?
        let assertion: String?
        let request: GeminiEphemeralTokenRequest
    }

    private let service: any AppAttestServicing
    private let keyStore: any AppAttestKeyStoring
    private let now: @Sendable () -> Date

    init(
        service: (any AppAttestServicing)? = nil,
        keyStore: (any AppAttestKeyStoring)? = nil,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.service = service ?? SystemAppAttestService()
        self.keyStore = keyStore ?? UserDefaultsAppAttestKeyStore()
        self.now = now
    }

    func authorizedBody(
        for request: GeminiEphemeralTokenRequest,
        endpoint: URL,
        transport: any GeminiTokenBrokerTransport
    ) async throws -> Data {
        guard service.isSupported else {
            throw GeminiTokenBrokerError.appAttestUnavailable
        }
        do {
            return try await authorize(
                request,
                endpoint: endpoint,
                transport: transport,
                mayResetKey: true
            )
        } catch let error as GeminiTokenBrokerError {
            throw error
        } catch {
            throw GeminiTokenBrokerError.appAttestFailed
        }
    }

    private func authorize(
        _ request: GeminiEphemeralTokenRequest,
        endpoint: URL,
        transport: any GeminiTokenBrokerTransport,
        mayResetKey: Bool
    ) async throws -> Data {
        let storedKeyID = keyStore.loadKeyID()
        let keyID: String
        let generatedNow: Bool
        if let storedKeyID, Self.isValidIdentifier(storedKeyID) {
            keyID = storedKeyID
            generatedNow = false
        } else {
            keyStore.clearKeyID()
            do {
                keyID = try await service.generateKey()
            } catch {
                throw GeminiTokenBrokerError.appAttestFailed
            }
            guard Self.isValidIdentifier(keyID) else {
                throw GeminiTokenBrokerError.appAttestFailed
            }
            keyStore.saveKeyID(keyID)
            generatedNow = true
        }

        let challenge = try await fetchChallenge(
            keyID: keyID,
            request: request,
            endpoint: endpoint,
            transport: transport
        )

        // attestKey is a one-time operation. If the broker no longer recognizes a
        // persisted key, replace it instead of attempting to attest it again.
        if challenge.mode == .attestation, !generatedNow {
            guard mayResetKey else {
                throw GeminiTokenBrokerError.appAttestFailed
            }
            keyStore.clearKeyID()
            return try await authorize(
                request,
                endpoint: endpoint,
                transport: transport,
                mayResetKey: false
            )
        }

        guard let clientData = Data(base64Encoded: challenge.clientData),
              (16 ... 16_384).contains(clientData.count) else {
            throw GeminiTokenBrokerError.invalidChallenge
        }
        let clientDataHash = Data(SHA256.hash(data: clientData))

        do {
            let attestationObject: Data?
            let assertion: Data?
            switch challenge.mode {
            case .attestation:
                attestationObject = try await service.attestKey(
                    keyID,
                    clientDataHash: clientDataHash
                )
                assertion = nil
            case .assertion:
                attestationObject = nil
                assertion = try await service.generateAssertion(
                    keyID,
                    clientDataHash: clientDataHash
                )
            }
            return try JSONEncoder().encode(AuthorizationRequest(
                keyId: keyID,
                challengeId: challenge.challengeId,
                clientData: challenge.clientData,
                attestationObject: attestationObject?.base64EncodedString(),
                assertion: assertion?.base64EncodedString(),
                request: request
            ))
        } catch {
            guard mayResetKey else {
                throw GeminiTokenBrokerError.appAttestFailed
            }
            keyStore.clearKeyID()
            return try await authorize(
                request,
                endpoint: endpoint,
                transport: transport,
                mayResetKey: false
            )
        }
    }

    private func fetchChallenge(
        keyID: String,
        request: GeminiEphemeralTokenRequest,
        endpoint: URL,
        transport: any GeminiTokenBrokerTransport
    ) async throws -> ChallengeResponse {
        var urlRequest = Self.request(to: endpoint)
        urlRequest.httpBody = try JSONEncoder().encode(ChallengeRequest(
            keyId: keyID,
            request: request
        ))
        let (data, response) = try await transport.data(for: urlRequest)
        guard (200 ..< 300).contains(response.statusCode) else {
            throw GeminiTokenBrokerError.rejected(statusCode: response.statusCode)
        }
        guard response.url == endpoint else {
            throw GeminiTokenBrokerError.redirectedEndpoint
        }
        guard response.tokenBrokerForbidsStorage else {
            throw GeminiTokenBrokerError.responseMayBeCached
        }
        guard let challenge = try? JSONDecoder().decode(ChallengeResponse.self, from: data),
              Self.isValidIdentifier(challenge.challengeId),
              let expiry = Self.date(from: challenge.expiresAt) else {
            throw GeminiTokenBrokerError.invalidChallenge
        }
        let remaining = expiry.timeIntervalSince(now())
        guard remaining >= 5, remaining <= 300 else {
            throw GeminiTokenBrokerError.invalidChallenge
        }
        return challenge
    }

    static func request(to endpoint: URL) -> URLRequest {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        return request
    }

    private static func isValidIdentifier(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed == value && (8 ... 512).contains(value.utf8.count)
    }

    private static func date(from value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }
}
