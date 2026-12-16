import Foundation

/// Recognize a destination only at a complete field boundary. “Type the
/// following text”, “dictate” and “type:” always bypass this grammar.
enum FieldLanguage {
    private static let fieldOnly = WholePhrase(#"(?:type|enter|input)(?: in| into)? (?:the |this |that )?search (?:box|bar|field)"#)
    private static let qualified = try! NSRegularExpression(
        pattern: #"^(?:type|enter|input)(?: in)? (.+?) (?:in|into) (?:the |this |that )?(?:(search|text) )?(?:box|bar|field)[.!?]?$"#,
        options: [.caseInsensitive])
    private static let typeIn = try! NSRegularExpression(pattern: #"^type in (.+)$"#, options: [.caseInsensitive])

    private static let nativeSearch = [
        WholePhrase(#"(?i)(?:open|launch|start) (?:the )?(spotify|maps)(?: app)?,? (?:and then|then|and) (?:search for|look up|find) (.+)"#),
        WholePhrase(#"(?i)search (spotify|maps) for (.+)"#)
    ]
    private static let trailingApp = WholePhrase(#"(?i)(?:search for|look up|find) (.+) (?:on|in) (spotify|maps)"#)

    // A literal "apple or pear" remains a query. Two competing destinations
    // or a condition on executing the search require clarification.
    private static let searchRequest = WholePhrase(#"(?i)(?:(?:open|launch|start) (?:the )?(?:spotify|maps)(?: app)?,? (?:and then|then|and) )?(?:search|look up|find) (.+)"#)
    static func ambiguousSearch(_ phrase: String) -> Bool {
        guard let request = searchRequest.capture(phrase) else { return false }
        let words = Set(request.lowercased().split { !$0.isLetter })
        if !words.isDisjoint(with: ["unless", "if"]) { return true }
        let sites: Set<Substring> = ["spotify", "maps", "reddit", "x", "twitter", "youtube", "instagram", "github", "linkedin"]
        return words.intersection(sites).count > 1 &&
            !words.isDisjoint(with: ["or", "and", "instead", "but", "not", "versus"])
    }

    static func search(_ phrase: String) -> [Action]? {
        func steps(_ app: String, _ query: String) -> [Action] {
            let music = app.lowercased() == "spotify"
            return [.open(music ? "Spotify" : "Maps"), music ? .navigate(.musicSearch) : .surface(.search), .type(query)]
        }
        for rule in nativeSearch {
            if let app = rule.capture(phrase), let query = rule.capture(phrase, index: 2) {
                return steps(app, query)
            }
        }
        if let app = trailingApp.capture(phrase, index: 2), let query = trailingApp.capture(phrase) {
            return steps(app, query)
        }
        return nil
    }

    static func actions(_ phrase: String) -> [Action]? {
        let lower = phrase.lowercased()
        guard ["type ", "enter ", "input "].contains(where: lower.hasPrefix),
              !lower.hasPrefix("type the following "), !lower.hasPrefix("type exactly "),
              !lower.hasPrefix("type exactly:"), !lower.hasPrefix("type exactly："),
              !lower.hasPrefix("type the words "), !lower.hasPrefix("enter text "),
              !lower.hasPrefix("input text ") else { return nil }
        if fieldOnly.match(lower.trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))) != nil {
            return [.surface(.search)]
        }
        let range = NSRange(phrase.startIndex..., in: phrase)
        if let match = qualified.firstMatch(in: phrase, range: range),
           let value = Range(match.range(at: 1), in: phrase) {
            let text = unquoted(String(phrase[value]))
            guard !text.isEmpty else { return nil }
            let kind = Range(match.range(at: 2), in: phrase).map { phrase[$0].lowercased() }
            let focus: [Action] = kind == "search" ? [.surface(.search)] : []
            return focus + [.type(text)]
        }
        if let match = typeIn.firstMatch(in: phrase, range: range),
           let value = Range(match.range(at: 1), in: phrase) {
            var text = String(phrase[value])
            if text.hasSuffix(".") && !text.hasSuffix("..") { text.removeLast() }
            guard !text.isEmpty else { return nil }
            return [.type(unquoted(text))]
        }
        return nil
    }

    private static func unquoted(_ text: String) -> String {
        if text.count > 2, let first = text.first, let last = text.last,
           ["\"\"", "“”", "''"].contains(String([first, last])) {
            return String(text.dropFirst().dropLast())
        }
        return text
    }

    private static let option = WholePhrase(#"(?:select|choose)(?: on)?(?: the)? ([a-z][a-z0-9 &+'-]{1,48})"#)
    static func selection(_ words: String) -> Action? {
        guard let label = option.capture(words) else { return nil }
        let tokens = Set(label.split(separator: " "))
        guard tokens.isDisjoint(with: ["all", "text", "word", "paragraph", "line", "sentence", "everything",
            "this", "that", "it", "first", "second", "third", "last", "next", "previous", "option",
            "one", "something", "anything", "another", "button", "field", "link", "two", "three", "left", "right"])
        else { return nil }
        // Only a verbatim UI label can satisfy an implied control.
        return .press("\"\(label)\"")
    }
}
