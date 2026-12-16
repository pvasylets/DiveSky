import AVFoundation
import Foundation
import Speech

/// The input tap owns its buffer only until the callback returns. Convert
/// to an independently owned buffer before crossing the isolation boundary.
/// Calls to append are serialized by the single input tap.
final class AnalyzerStream: AudioSink, @unchecked Sendable {
    private let converter: AVAudioConverter
    private let continuation: AsyncThrowingStream<AnalyzerInput, Error>.Continuation
    let input: AsyncThrowingStream<AnalyzerInput, Error>

    init(from source: AVAudioFormat, to destination: AVAudioFormat) throws {
        guard let converter = AVAudioConverter(from: source, to: destination) else {
            throw DesktopError.unsupported("Could not convert microphone audio for local speech.")
        }
        self.converter = converter
        (input, continuation) = AsyncThrowingStream.makeStream(bufferingPolicy: .bufferingOldest(128))
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        let format = converter.outputFormat
        let capacity = ceil(Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate)
        guard capacity > 0, let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(capacity) + 32)
        else { return }
        var error: NSError?
        let source = SingleBuffer(buffer)
        let status = converter.convert(to: out, error: &error) { _, flag in
            source.take(flag)
        }
        if status == .error {
            continuation.finish(throwing: DesktopError.unsupported("Couldn’t convert speech. Try again."))
        } else if out.frameLength > 0, case .dropped = continuation.yield(AnalyzerInput(buffer: out)) {
            continuation.finish(throwing: DesktopError.unsupported("Speech processing fell behind. Please repeat."))
        }
    }

    func end() { continuation.finish() }

    /// Synchronously consumed by AVAudioConverter.convert.
    private final class SingleBuffer: @unchecked Sendable {
        var buffer: AVAudioPCMBuffer?
        init(_ value: AVAudioPCMBuffer) { buffer = value }
        func take(_ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
            defer { buffer = nil }
            status.pointee = buffer == nil ? .noDataNow : .haveData
            return buffer
        }
    }
}
