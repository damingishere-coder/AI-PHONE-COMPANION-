import Foundation

private enum GeminiLiveTransportError: LocalizedError {
    case closed(code: Int, reason: String?)

    var errorDescription: String? {
        switch self {
        case let .closed(code, reason):
            if let reason, !reason.isEmpty {
                return "WebSocket closed (\(code)): \(reason)"
            }
            return "WebSocket closed (\(code))."
        }
    }
}

@MainActor
protocol GeminiLiveTransport: AnyObject {
    func connect(to url: URL) async throws
    func send(_ text: String) async throws
    func receive() async throws -> String
    func disconnect() async
}

@MainActor
final class URLSessionGeminiLiveTransport: GeminiLiveTransport {
    private var task: URLSessionWebSocketTask?

    func connect(to url: URL) async throws {
        let task = URLSession.shared.webSocketTask(with: url)
        self.task = task
        task.resume()
    }

    func send(_ text: String) async throws {
        guard let task else { throw AppError.voice(.notPrepared) }
        try await task.send(.string(text))
    }

    func receive() async throws -> String {
        guard let task else { throw AppError.voice(.notPrepared) }
        do {
            switch try await task.receive() {
            case let .string(text):
                return text
            case let .data(data):
                guard let text = String(data: data, encoding: .utf8) else {
                    throw AppError.voice(.invalidServerMessage)
                }
                return text
            @unknown default:
                throw AppError.voice(.invalidServerMessage)
            }
        } catch {
            let code = task.closeCode
            guard code != .invalid else { throw error }
            let reason = task.closeReason.flatMap { String(data: $0, encoding: .utf8) }
            throw GeminiLiveTransportError.closed(code: code.rawValue, reason: reason)
        }
    }

    func disconnect() async {
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
    }
}
