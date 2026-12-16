import Foundation

/// Only product vocabulary and the selected app's short name. Window
/// titles, field values, browsing history and dictated text are excluded.
public enum SpeechVocabulary {
    public static func hints(language: String, appName: String? = nil) -> [String] {
        guard let speech = LanguageCatalog.current?.speech else { return [] }
        var values = (speech.hints[language] ?? speech.hints["en"] ?? []) + speech.shared
        if let appName, !appName.isEmpty, appName.count <= 40, !values.contains(appName),
           appName.allSatisfy({ $0.isLetter || $0.isNumber || " .-".contains($0) }) {
            values.append(appName)
        }
        return Array(values.prefix(95))
    }

    /// Repairs are confined to complete spoken destinations.
    static let destinations = LanguageCatalog.current?.repairs ?? [:]
}
