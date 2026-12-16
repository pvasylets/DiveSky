import AVFoundation
import DiveSkyCore
import Speech

/// One analyzer per utterance. Results may replace an unstable suffix,
/// while finalized segments are immutable. Never route a volatile result.
@MainActor
final class EnglishTranscription {
    let transcriber: SpeechTranscriber
    let analyzer: SpeechAnalyzer
    let format: AVAudioFormat

    private init(locale: Locale, appName: String?) async throws {
        let module = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        guard await AssetInventory.status(forModules: [module]) == .installed,
              let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module])
        else { throw DesktopError.unsupported("Local English speech assets are unavailable.") }
        self.format = format
        transcriber = module
        analyzer = SpeechAnalyzer(modules: [module])
        let context = AnalysisContext()
        context.contextualStrings[.general] = SpeechVocabulary.hints(language: "en", appName: appName)
        try await analyzer.setContext(context)
        try await analyzer.prepareToAnalyze(in: format)
    }

    static func installed(locale: Locale, appName: String?) async throws -> EnglishTranscription? {
        guard locale.language.languageCode?.identifier == "en", SpeechTranscriber.isAvailable,
              let match = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else { return nil }
        return try await EnglishTranscription(locale: match, appName: appName)
    }

    func process(_ source: AnalyzerStream) async throws {
        do {
            _ = try await analyzer.analyzeSequence(source.input)
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }

    static func prepareAssets() async throws {
        let locale = Locale(identifier: "en-US")
        let module = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        // A fresh user profile may have no transcription subscription yet.
        // Never evict another locale to make space.
        if await AssetInventory.status(forModules: [module]) == .installed { return }
        try await AssetInventory.reserve(locale: locale)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await request.downloadAndInstall()
        }
        guard await AssetInventory.status(forModules: [module]) == .installed else {
            throw DesktopError.unsupported("English transcription is unavailable on this Mac.")
        }
    }

    func collect(_ partial: (String) -> Void) async throws -> String {
        var committed = ""
        for try await result in transcriber.results {
            try Task.checkCancellation()
            let next = committed + String(result.text.characters)
            if result.isFinal { committed = next }
            partial(next.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return committed.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
