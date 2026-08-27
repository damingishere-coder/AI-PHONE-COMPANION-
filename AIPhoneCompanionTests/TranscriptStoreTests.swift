import Foundation
import Testing
@testable import AIPhoneCompanionCore

struct TranscriptStoreTests {
    @Test("Transcript fragments coalesce into ordered user and companion turns")
    func accumulation() {
        var accumulator = TranscriptAccumulator()
        let start = Date(timeIntervalSince1970: 100)
        accumulator.receive(role: .user, fragment: "我明天", isFinal: false, at: start)
        accumulator.receive(role: .user, fragment: "明天下午要面试", isFinal: false, at: start.addingTimeInterval(1))
        accumulator.receive(role: .companion, fragment: "嗯，", isFinal: false, at: start.addingTimeInterval(2))
        accumulator.receive(role: .companion, fragment: "有点紧张吗？", isFinal: true, at: start.addingTimeInterval(3))

        let turns = accumulator.finish()
        #expect(turns.count == 2)
        #expect(turns[0].role == .user)
        #expect(turns[0].text == "我明天下午要面试")
        #expect(turns[1].role == .companion)
        #expect(turns[1].text == "嗯，有点紧张吗？")

        accumulator.receive(
            role: .user,
            fragment: "第二轮回答",
            isFinal: false,
            at: start.addingTimeInterval(4)
        )
        _ = accumulator.completeTurn()
        #expect(accumulator.snapshot.map(\.text) == [
            "我明天下午要面试", "嗯，有点紧张吗？", "第二轮回答"
        ])
    }

    @Test("Transcript JSON persists by opaque reference and rejects path traversal")
    func fileRoundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("taya-transcript-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileTranscriptStore(baseDirectory: directory)
        let transcript = CallTranscript(
            callId: UUID(),
            taId: UUID(),
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: Date(timeIntervalSince1970: 200),
            turns: [ConversationTurn(
                role: .user,
                text: "我明天下午要面试。",
                startedAt: Date(timeIntervalSince1970: 110),
                endedAt: Date(timeIntervalSince1970: 112)
            )]
        )

        let reference = try await store.save(transcript)
        #expect(!reference.contains("/"))
        #expect(try await store.load(reference: reference) == transcript)
        await #expect(throws: TranscriptStoreError.invalidReference) {
            try await store.load(reference: "../private.json")
        }
        await #expect(throws: TranscriptStoreError.invalidReference) {
            try await store.load(reference: "private.json")
        }
    }
}
