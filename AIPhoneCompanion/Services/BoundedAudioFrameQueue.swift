import Foundation

/// Keeps realtime playback latency bounded. When a producer outruns playback,
/// stale audio is discarded first so the TA never speaks several seconds late.
public struct BoundedAudioFrameQueue: Sendable {
    public let capacity: Int
    private var storage: [AudioFrame] = []

    public init(capacity: Int) {
        precondition(capacity > 0)
        self.capacity = capacity
        storage.reserveCapacity(capacity)
    }

    public var count: Int { storage.count }
    public var isEmpty: Bool { storage.isEmpty }

    @discardableResult
    public mutating func enqueue(_ frame: AudioFrame) -> AudioFrame? {
        var discarded: AudioFrame?
        if storage.count == capacity {
            discarded = storage.removeFirst()
        }
        storage.append(frame)
        return discarded
    }

    public mutating func dequeue() -> AudioFrame? {
        guard !storage.isEmpty else { return nil }
        return storage.removeFirst()
    }

    public mutating func removeAll() {
        storage.removeAll(keepingCapacity: true)
    }
}
