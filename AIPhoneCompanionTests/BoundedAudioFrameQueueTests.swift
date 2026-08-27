import Foundation
import Testing
@testable import AIPhoneCompanionCore

struct BoundedAudioFrameQueueTests {
    @Test("Playback queue keeps newest frames and never exceeds capacity")
    func boundedQueue() throws {
        var queue = BoundedAudioFrameQueue(capacity: 2)
        let first = AudioFrame(pcmData: Data([1]), sampleRate: 24_000, channelCount: 1)
        let second = AudioFrame(pcmData: Data([2]), sampleRate: 24_000, channelCount: 1)
        let third = AudioFrame(pcmData: Data([3]), sampleRate: 24_000, channelCount: 1)

        #expect(queue.enqueue(first) == nil)
        #expect(queue.enqueue(second) == nil)
        #expect(queue.enqueue(third) == first)
        #expect(queue.count == 2)
        #expect(queue.dequeue() == second)
        #expect(queue.dequeue() == third)
        #expect(queue.dequeue() == nil)
    }

    @Test("Clearing playback queue removes every pending frame")
    func clearsQueue() {
        var queue = BoundedAudioFrameQueue(capacity: 4)
        _ = queue.enqueue(AudioFrame(
            pcmData: Data([1, 2]),
            sampleRate: 24_000,
            channelCount: 1
        ))
        queue.removeAll()
        #expect(queue.isEmpty)
    }

    @Test("Long producer bursts keep playback memory bounded")
    func stressQueue() throws {
        var queue = BoundedAudioFrameQueue(capacity: 64)
        for index in 0 ..< 10_000 {
            _ = queue.enqueue(AudioFrame(
                pcmData: Data([UInt8(index % 251)]),
                sampleRate: 24_000,
                channelCount: 1
            ))
            #expect(queue.count <= 64)
        }
        #expect(queue.count == 64)
        let outcome = queue.dequeue()
        let firstRetained = try #require(outcome)
        #expect(firstRetained.pcmData == Data([UInt8((10_000 - 64) % 251)]))
    }
}
