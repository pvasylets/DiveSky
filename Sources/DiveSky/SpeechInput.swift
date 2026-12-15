import AVFoundation
import Foundation
import Speech
import os

// SpeechKit consumes buffers from an audio thread. Serialize the two stream
// operations so ending a turn cannot race the last buffer.
private final class SpeechStream: @unchecked Sendable {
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
    private let sound = OSAllocatedUnfairLock(initialState: ContinuousClock().now)
    private let peak = OSAllocatedUnfairLock(initialState: Float.zero)
    func takePeak() -> Float {
        peak.withLock { value in
            defer { value = 0 }
            return value
        }
    }

    var lastSound: ContinuousClock.Instant { sound.withLock { $0 } }
    private var recognition: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    private var stream: SpeechStream?
    private var tapInstalled = false
    private var generation = 0

    func start(locale: Locale, deliver: @escaping @MainActor (String?, String?, Bool) -> Void) async throws {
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
        if locale.language.languageCode?.identifier == "en" {
            request.contextualStrings = ["Computer", "right", "down", "left", "up", "open 2048", "stop", "show controls",
                                         "click", "type", "read window", "scroll down", "scroll up"]
        } else if locale.language.languageCode?.identifier == "ru" {
            request.contextualStrings = ["Компьютер", "вправо", "вниз", "влево", "вверх", "стоп", "покажи элементы", "нажми"]
        }
        let node = audio.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            throw DesktopError.unsupported("No microphone input is available.")
        }
        let stream = SpeechStream(request)
        let sound = self.sound
        let peak = self.peak
        sound.withLock { $0 = ContinuousClock().now }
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
            if power >= 0.000064 {
                sound.withLock { $0 = ContinuousClock().now }
            }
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
    }

    func finish() {
        stopAudio()
        stream?.end()
    }

    func cancel() {
        generation += 1
        stopAudio()
        stream?.end()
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
