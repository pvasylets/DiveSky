import DiveSkyCore
import AVFoundation
import Foundation
import Speech
import os

protocol AudioSink: AnyObject, Sendable {
    func append(_ buffer: AVAudioPCMBuffer)
    func end()
}

// SpeechKit consumes buffers from an audio thread. Serialize the two stream
// operations so ending a turn cannot race the last buffer.
private final class SpeechStream: AudioSink, @unchecked Sendable {
    private let lock = NSLock()
    private let request: SFSpeechAudioBufferRecognitionRequest
    private var ended = false

    init(_ request: SFSpeechAudioBufferRecognitionRequest) { self.request = request }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            if !ended { request.append(buffer) }
        }
    }

    func end() {
        lock.withLock {
            guard !ended else { return }
            ended = true
            request.endAudio()
        }
    }
}

@MainActor
final class SpeechInput {
    private let audio = AVAudioEngine()
    private let sound = OSAllocatedUnfairLock(initialState: SpeechActivity())
    private let peak = OSAllocatedUnfairLock(initialState: Float.zero)
    func takePeak() -> Float {
        peak.withLock { value in
            defer { value = 0 }
            return value
        }
    }

    var activity: SpeechActivity { sound.withLock { $0 } }
    var lastSound: ContinuousClock.Instant { activity.lastSound }
    private var recognition: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    private var stream: (any AudioSink)?
    private var analysis: Task<Void, Never>?
    private var engine: EnglishTranscription?
    private var tapInstalled = false
    private var generation = 0

    func start(locale: Locale, appName: String? = nil, deliver: @escaping @MainActor (String?, String?, Bool) -> Void) async throws {
        cancel()
        let id = generation
        let microphone: Bool
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            microphone = await AVCaptureDevice.requestAccess(for: .audio)
        } else {
            microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        }
        guard microphone else {
            throw DesktopError.unsupported("Allow Microphone access to speak a command. You can also type it.")
        }
        try Task.checkCancellation()
        let local = try? await EnglishTranscription.installed(locale: locale, appName: appName)
        try Task.checkCancellation()
        guard generation == id else { throw CancellationError() }
        let node = audio.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            throw DesktopError.unsupported("No microphone input is available.")
        }
        let stream: any AudioSink
        if let local {
            let input = try AnalyzerStream(from: format, to: local.format)
            stream = input
            engine = local
            analysis = Task { [weak self] in
                do {
                    async let processing: Void = local.process(input)
                    let text = try await local.collect { partial in
                        guard self?.generation == id else { return }
                        deliver(partial, nil, false)
                    }
                    try await processing
                    guard self?.generation == id else { return }
                    self?.cancel()
                    deliver(text, nil, true)
                } catch {
                    guard self?.generation == id, !Task.isCancelled else { return }
                    self?.cancel()
                    deliver(nil, error.localizedDescription, false)
                }
            }
        } else {
            stream = try await legacyStream(locale: locale, appName: appName, id: id, deliver: deliver)
        }
        let sound = self.sound
        let peak = self.peak
        sound.withLock { $0 = SpeechActivity() }
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { @Sendable buffer, _ in
            stream.append(buffer)
            guard buffer.frameLength > 0, let samples = buffer.floatChannelData?.pointee else { return }
            let count = Int(buffer.frameLength)
            var energy: Float = 0
            for index in 0..<count {
                let value = samples[index]
                energy += value * value
            }
            let power = energy / Float(count)
            let level = min(1, max(0, (sqrt(power) - 0.002) * 22))
            peak.withLock { $0 = max($0, level) }
            let seconds = Double(count) / buffer.format.sampleRate
            sound.withLock { $0.observe(power: power, seconds: seconds, at: .now) }
        }
        tapInstalled = true
        self.stream = stream
        audio.prepare()
        do {
            try audio.start()
        } catch {
            cancel()
            throw error
        }
    }

    private func legacyStream(locale: Locale, appName: String?, id: Int,
                              deliver: @escaping @MainActor (String?, String?, Bool) -> Void) async throws -> SpeechStream {
        let speech: SFSpeechRecognizerAuthorizationStatus
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            speech = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { @Sendable status in continuation.resume(returning: status) }
            }
        } else {
            speech = SFSpeechRecognizer.authorizationStatus()
        }
        try Task.checkCancellation()
        guard generation == id else { throw CancellationError() }
        guard speech == .authorized else {
            throw DesktopError.unsupported("Allow Speech Recognition access, or type the command.")
        }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition else {
            throw DesktopError.unsupported("On-device speech is unavailable for this language. Try another language or type.")
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.taskHint = .confirmation
        let language = locale.language.languageCode?.identifier ?? "en"
        request.contextualStrings = SpeechVocabulary.hints(language: language, appName: appName)
        self.recognizer = recognizer
        recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let final = result?.isFinal ?? false
            let message = error?.localizedDescription
            Task { @MainActor in
                guard let self, self.generation == id else { return }
                if final || (message != nil && text == nil) { self.cancel() }
                deliver(text, message, final)
            }
        }
        return SpeechStream(request)
    }

    func finish() {
        stopAudio()
        stream?.end()
    }

    func cancel() {
        generation += 1
        stopAudio()
        stream?.end()
        analysis?.cancel()
        analysis = nil
        if let analyzer = engine?.analyzer { Task { await analyzer.cancelAndFinishNow() } }
        engine = nil
        recognition?.cancel()
        recognition = nil
        recognizer = nil
        stream = nil
    }

    private func stopAudio() {
        audio.stop()
        if tapInstalled {
            audio.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
    }
}
