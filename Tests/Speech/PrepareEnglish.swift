import Foundation
import Speech

/// Run from a disposable app bundle so the Speech service can associate
/// a locale reservation with an application on a fresh CI runner. No audio.
@main
struct PrepareEnglish {
    static func main() async {
        do {
            let locale = Locale(identifier: "en-US")
            let module = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
            print("Transcriber available", SpeechTranscriber.isAvailable)
            print("Initial asset status", await AssetInventory.status(forModules: [module]))
            if await AssetInventory.status(forModules: [module]) != .installed {
                let added = try await AssetInventory.reserve(locale: locale)
                print("New reservation", added)
                // Let the system service process the new locale reservation.
                try await Task.sleep(for: .seconds(2))
                if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
                    try await request.downloadAndInstall()
                }
            }
            print("Final asset status", await AssetInventory.status(forModules: [module]))
        } catch {
            // The production replay below is authoritative. Always attempt
            // it, including on runners where this preparation step failed.
            print("Asset preparation unavailable", error.localizedDescription)
        }
    }
}
