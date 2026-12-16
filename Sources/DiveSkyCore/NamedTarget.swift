import Foundation

/// Resolve an explicit target kind before the generic website or control
/// lookup. Preserve the label as a single literal, including words like "then".
enum NamedTarget {
    private static let trailingRole = WholePhrase(#"(click|tap|press|choose|select|activate|hit|focus)(?: on)?(?: the)? (["“«'])([^"“”«»]+)(["”»']) (button|tab|link|option|text box|text field|field)"#)
    private static let singleQuoted = WholePhrase(#"(?:click|tap|press|activate|select|choose)(?: on)?(?: the)?(?: (button|tab|link|option|text box|text field|field))? '([^'“”«»"]+)'"#)

    static func reorder(_ phrase: String) -> String {
        guard phrase.contains(where: { "\"“«'".contains($0) }) else { return phrase }
        let words = CommandParser.canonical(phrase)
        if let label = singleQuoted.capture(words, index: 2) {
            let kind = singleQuoted.capture(words).map { $0 + " " } ?? ""
            return "click the \(kind)\"\(label)\""
        }
        guard let match = trailingRole.match(words) else { return phrase }
        func part(_ index: Int) -> String {
            guard let span = Range(match.range(at: index), in: words) else { return "" }
            return String(words[span])
        }
        let delimiters = ["\"": "\"", "“": "”", "«": "»", "'": "'"]
        guard delimiters[part(2)] == part(4), part(2) != "'" || !part(3).contains("'") else { return phrase }
        return "click the \(part(5)) \"\(part(3))\""
    }

    /// "Open the GitHub app" explicitly requests an installed application.
    /// The shorter "open GitHub" still resolves to the website.
    static func appName(_ destination: String) -> String? {
        let lower = destination.lowercased()
        guard let suffix = [" application", " app"].first(where: lower.hasSuffix) else { return nil }
        let name = String(destination.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !name.contains(where: { "/:@\\".contains($0) }) else { return nil }
        return name
    }
}
