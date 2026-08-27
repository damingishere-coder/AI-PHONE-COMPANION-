import Foundation
import OSLog

public struct AppLogger: Sendable {
    private let logger: Logger

    public init(category: String) {
        logger = Logger(subsystem: "com.aiphonecompanion.app", category: category)
    }

    public func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
    }

    public func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    public func error(_ message: String) {
        logger.error("\(message, privacy: .private(mask: .hash))")
    }
}
