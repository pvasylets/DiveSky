import AVFoundation
import Foundation
import Testing
import DiveSkyCore
@testable import DiveSky

/// Replay 32 ms audio buffers in wall-clock time without microphone access.
/// Report failures in the denominator, even when no partial is emitted.
@Test @MainActor func timeEnglishStreaming() async throws {
    guard ProcessInfo.processInfo.environment["DIVESKY_TIME_SPEECH"] == "1" else { return }
    let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: ".build/speech")
    try await EnglishTranscription.prepareAssets()
    let reference = try String(contentsOf: folder.appending(path: "reference.tsv"), encoding: .utf8)
    let noise = ProcessInfo.processInfo.environment["DIVESKY_TIME_NOISE"] == "1"
    let output = folder.appending(path: noise ? "timing-noise.tsv" : "timing.tsv")
    try Data().write(to: output)
    let file = try FileHandle(forWritingTo: output)
    defer { try? file.close() }
    for line in reference.split(separator: "\n") {
        let name = String(line.prefix(while: { $0 != "\t" }))
        try #require(!name.contains("/") && !name.isEmpty)
        guard name.hasSuffix("-noise") == noise else { continue }
        let audio = try AVAudioFile(forReading: folder.appending(path: name + ".wav"))
        let engine = try await EnglishTranscription.installed(locale: Locale(identifier: "en-US"), appName: nil)
        let session = try #require(engine)
        let stream = try AnalyzerStream(from: audio.processingFormat, to: session.format)
        let length = Double(audio.length) / audio.processingFormat.sampleRate
        // Keep background sound after the utterance. Ending a noisy
        // fixture with digital silence hides stuck voice activity detectors.
        var tail = [Float](repeating: 0, count: 512)
        if noise {
            let name = String(name.dropLast("-noise".count))
            let clean = try AVAudioFile(forReading: folder.appending(path: name + ".wav"))
            let cleanBlock = try #require(AVAudioPCMBuffer(pcmFormat: clean.processingFormat, frameCapacity: 512))
            let mixedBlock = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 512))
            try clean.read(into: cleanBlock)
            try audio.read(into: mixedBlock)
            let signal = try #require(cleanBlock.floatChannelData?[0])
            let mixed = try #require(mixedBlock.floatChannelData?[0])
            for i in 0..<min(512, Int(cleanBlock.frameLength), Int(mixedBlock.frameLength)) {
                tail[i] = mixed[i] - signal[i]
            }
            audio.framePosition = 0
        }
        let now = ContinuousClock.now
        var first: Double?
        var activity = SpeechActivity(now: now)
        var voice = VoiceTurn()
        let processing = Task { try await session.process(stream) }
        let collecting = Task { @MainActor in
            try await session.collect { phrase in
                if !phrase.isEmpty && first == nil { first = Timing.milliseconds(now.duration(to: .now)) }
                voice.update(phrase, at: .now)
            }
        }
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 512))
        var sent = 0
        var cut = false
        while .now < now + .seconds(length + 2.5) {
            if audio.framePosition < audio.length {
                try audio.read(into: buffer, frameCount: 512)
            } else {
                buffer.frameLength = 512
                tail.withUnsafeBufferPointer { samples in
                    if let base = samples.baseAddress { buffer.floatChannelData?[0].update(from: base, count: 512) }
                }
            }
            if let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 {
                let signal = UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength))
                let power = signal.reduce(Float(0), { $0 + $1 * $1 }) / Float(signal.count)
                activity.observe(power: power, seconds: Double(signal.count) / audio.processingFormat.sampleRate, at: .now)
            }
            stream.append(buffer)
            sent += Int(buffer.frameLength)
            try await Task.sleep(until: now + .seconds(Double(sent) / audio.processingFormat.sampleRate),
                                 clock: .continuous)
            if voice.isReady(at: .now, lastSound: activity.lastSound, heardSpeech: activity.heardSpeech) {
                cut = audio.framePosition < audio.length
                break
            }
        }
        stream.end()
        let end = Timing.milliseconds(activity.lastSound.duration(to: .now))
        try await processing.value
        let result = try await collecting.value
        let final = Timing.milliseconds(activity.lastSound.duration(to: .now))
        let row = "\(name)\t\(first ?? -1)\t\(end)\t\(final)\t\(cut)\t\(result)\n"
        try file.write(contentsOf: Data(row.utf8))
    }
}

@Test func steadyNoiseDoesNotKeepTheTurnAlive() {
    for power: Float in [0, 0.00012, 0.0005, 0.0011] {
        let start = ContinuousClock.now
        var activity = SpeechActivity(now: start)
        for sample in 1...40 {
            activity.observe(power: power, seconds: 0.025, at: start + .milliseconds(sample * 25))
        }
        #expect(!activity.heardSpeech)
        for sample in 41...48 {
            activity.observe(power: 0.012, seconds: 0.025, at: start + .milliseconds(sample * 25))
        }
        #expect(activity.heardSpeech)
        for sample in 49...80 {
            activity.observe(power: power, seconds: 0.025, at: start + .milliseconds(sample * 25))
        }
        #expect(activity.lastSound == start + .milliseconds(1200))
        var turn = VoiceTurn()
        turn.update("Open LinkedIn", at: start + .milliseconds(1250))
        #expect(turn.isReady(at: start + .milliseconds(1640), lastSound: activity.lastSound,
                             heardSpeech: activity.heardSpeech))
        #expect(!turn.isReady(at: start + .milliseconds(1640), lastSound: activity.lastSound,
                              heardSpeech: activity.heardSpeech, dictating: true))
    }
}
