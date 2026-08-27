@preconcurrency import AVFoundation
import Foundation

private final class ConverterInputState: @unchecked Sendable {
    private let lock = NSLock()
    private var hasSuppliedInput = false

    func takeInput() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !hasSuppliedInput else { return false }
        hasSuppliedInput = true
        return true
    }
}

extension AVAudioPCMBuffer {
    static func fromInterleavedPCM(_ data: Data, format: AVAudioFormat) throws -> AVAudioPCMBuffer {
        guard format.isInterleaved else { throw AppError.audio(.invalidFormat) }
        let bytesPerFrame = Int(format.streamDescription.pointee.mBytesPerFrame)
        guard bytesPerFrame > 0,
              !data.isEmpty,
              data.count.isMultiple(of: bytesPerFrame),
              let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: AVAudioFrameCount(data.count / bytesPerFrame)
              ) else {
            throw AppError.audio(.invalidFormat)
        }
        buffer.frameLength = buffer.frameCapacity
        let audioBuffer = buffer.mutableAudioBufferList.pointee.mBuffers
        guard let destination = audioBuffer.mData,
              Int(audioBuffer.mDataByteSize) >= data.count else {
            throw AppError.audio(.invalidFormat)
        }
        data.withUnsafeBytes { source in
            guard let sourceAddress = source.baseAddress else { return }
            destination.copyMemory(from: sourceAddress, byteCount: data.count)
        }
        return buffer
    }

    func rawPCMData() throws -> Data {
        guard let pointer = audioBufferList.pointee.mBuffers.mData else {
            throw AppError.audio(.invalidFormat)
        }
        return Data(
            bytes: pointer,
            count: Int(audioBufferList.pointee.mBuffers.mDataByteSize)
        )
    }
}

extension AVAudioConverter {
    func converted(_ input: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
        guard input.format == inputFormat else { throw AppError.audio(.invalidFormat) }
        let capacity = AVAudioFrameCount(ceil(
            Double(input.frameLength) * outputFormat.sampleRate / inputFormat.sampleRate
        ))
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else {
            throw AppError.audio(.invalidFormat)
        }
        let inputState = ConverterInputState()
        var conversionError: NSError?
        convert(to: output, error: &conversionError) { _, status in
            guard inputState.takeInput() else {
                status.pointee = .noDataNow
                return nil
            }
            status.pointee = .haveData
            return input
        }
        if let conversionError {
            throw AppError.audio(.conversionFailed(conversionError.localizedDescription))
        }
        return output
    }
}
