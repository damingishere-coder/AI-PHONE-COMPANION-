import Foundation

public enum TranscriptStoreError: LocalizedError, Equatable {
    case invalidReference

    public var errorDescription: String? {
        switch self {
        case .invalidReference: "通话文字记录引用无效。"
        }
    }
}

public actor FileTranscriptStore {
    public static let shared = FileTranscriptStore()

    private let directory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(baseDirectory: URL? = nil) {
        if let baseDirectory {
            directory = baseDirectory
        } else {
            let root = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? FileManager.default.temporaryDirectory
            directory = root
                .appendingPathComponent("AIPhoneCompanion", isDirectory: true)
                .appendingPathComponent("Transcripts", isDirectory: true)
        }
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    /// Returns an opaque relative reference suitable for CallRecord. Raw text
    /// never enters app logs or the main recent-calls product surface.
    public func save(_ transcript: CallTranscript) throws -> String {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: nil
        )
        let reference = "\(transcript.callId.uuidString.lowercased()).json"
        let url = directory.appendingPathComponent(reference, isDirectory: false)
        try encoder.encode(transcript).write(to: url, options: [.atomic])
        #if os(iOS)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: url.path
        )
        #endif
        return reference
    }

    public func load(reference: String) throws -> CallTranscript {
        guard Self.isValid(reference) else { throw TranscriptStoreError.invalidReference }
        let data = try Data(contentsOf: directory.appendingPathComponent(reference))
        return try decoder.decode(CallTranscript.self, from: data)
    }

    public func deleteAll() throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        let files = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        for file in files {
            let stem = file.deletingPathExtension().lastPathComponent
            guard file.pathExtension.lowercased() == "json", UUID(uuidString: stem) != nil else {
                continue
            }
            try FileManager.default.removeItem(at: file)
        }
        if (try FileManager.default.contentsOfDirectory(atPath: directory.path)).isEmpty {
            try FileManager.default.removeItem(at: directory)
        }
    }

    private static func isValid(_ reference: String) -> Bool {
        guard !reference.isEmpty,
              reference == (reference as NSString).lastPathComponent,
              reference.hasSuffix(".json"),
              !reference.contains("..") else { return false }
        let stem = (reference as NSString).deletingPathExtension
        return UUID(uuidString: stem) != nil
    }
}
