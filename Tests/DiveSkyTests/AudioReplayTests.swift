import AVFoundation
import DiveSkyCore
import Foundation
import Testing
@testable import DiveSky

/// Run with DIVESKY_REPLAY=1 after generating local fixtures. Store results
/// in the ignored build directory. Never open the microphone.
@Test @MainActor func replayEnglishAudio() async throws {
    guard ProcessInfo.processInfo.environment["DIVESKY_REPLAY"] == "1" else { return }
    let human = ProcessInfo.processInfo.environment["DIVESKY_READ_SPEECH"] == "1"
    let longForm = ProcessInfo.processInfo.environment["DIVESKY_LONG_SPEECH"] == "1"
    let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: longForm ? ".build/long-speech" : human ? ".build/read-speech" : ".build/speech")
    let reference = try String(contentsOf: folder.appending(path: "reference.tsv"), encoding: .utf8)
    try #require(!reference.isEmpty)
    let stream = ProcessInfo.processInfo.environment["DIVESKY_STREAM"] == "1"
    let output = folder.appending(path: stream ? "stream.tsv" : "apple.tsv")
    try Data().write(to: output)
    let file = try FileHandle(forWritingTo: output)
    defer { try? file.close() }
    try await EnglishTranscription.prepareAssets()
    for line in reference.split(separator: "\n") {
        let name = String(line.prefix(while: { $0 != "\t" }))
        try #require(!name.contains("/") && !name.isEmpty)
        let engine = try await EnglishTranscription.installed(locale: Locale(identifier: "en-US"), appName: nil)
        let session = try #require(engine)
        let audio = try AVAudioFile(forReading: folder.appending(path: name + ".wav"))
        let now = ContinuousClock.now
        let text: String
        if stream {
            let source = try AnalyzerStream(from: audio.processingFormat, to: session.format)
            async let process: Void = session.process(source)
            let reading = Task { @MainActor in
                defer { source.end() }
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 512))
                while audio.framePosition < audio.length {
                    try audio.read(into: buffer, frameCount: 512)
                    source.append(buffer)
                    try await Task.sleep(for: .milliseconds(5))
                }
            }
            text = try await session.collect { _ in }
            try await reading.value
            try await process
        } else {
            let analyzer = session.analyzer
            let reading = Task { try await analyzer.start(inputAudioFile: audio, finishAfterFile: true) }
            text = try await session.collect { _ in }
            try await reading.value
        }
        let duration = now.duration(to: .now)
        try file.write(contentsOf: Data("\(name)\t\(text)\t\(duration)\n".utf8))
    }
}
