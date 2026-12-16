import Foundation

/// In-memory scratch text. No simulated keystrokes, clipboard access, or
/// automatic insertion while listening. The UI binds a version to one editor.
public struct Dictation: Equatable, Sendable {
    public enum Result: Equatable, Sendable {
        case updated, unchanged, review, paused, discard, revise(String), command(String)
        case problem(String)
    }

    public let editor: UUID
    public private(set) var text = ""
    public private(set) var active = true
    private var undo: [String] = []
    private var original: String?
    public static let limit = 16_000

    public init(editor: UUID) { self.editor = editor }
    public mutating func pause() { active = false }
    public mutating func resume() { active = true }
    @discardableResult
    public mutating func change(to new: String, revision: Bool = false) -> Result {
        guard new.count <= Self.limit else { return .problem("Draft is full. Review the current text.") }
        guard new != text else { return .unchanged }
        if revision && original == nil { original = text }
        undo = Array((undo + [text]).suffix(20))
        text = new
        return .updated
    }

    private static let restore = WholePhrase(#"(?:(?:actually|please),? )?(?:keep|restore|use|put back|bring back|go back to) (?:my |the )?(?:original )?(?:first|1st|opening) (?:sentence|paragraph)(?: as it was| to the original)?"#)
    private static let leave = WholePhrase(#"(?:leave|save|keep) (?:it|this|that|the post) as (?:a )?draft"#)
    private static let replace = try! NSRegularExpression(pattern: #"^replace (.+?) with (.+)$"#, options: [.caseInsensitive])
    private static let edit = WholePhrase(#"(?:(?:make (?:it|this|that|the post|the draft)(?: sound)?|rewrite (?:it|this|that) to (?:sound|be)) (?:a bit |a little )?(?:more |less )?(?:shorter|concise|casual|formal|friendly|friendlier|professional|natural|conversational|polished|clearer|direct|warmer)(?: and (?:add|include) a question(?: at the end)?)?|(?:add|include) a question(?: at the end)?|fix (?:the |my )?(?:grammar|spelling|punctuation|typos)|shorten (?:this|that|it|the post|the draft))"#)

    public mutating func hear(_ value: String) -> Result {
        let raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
        var words = CommandLanguage.normalize(CommandParser.canonical(raw))
            .trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        if raw.lowercased().hasPrefix("literal ") { return append(String(raw.dropFirst(8))) }
        for lead in ["literal: ", "type the following words: ", "type exactly: ", "type the words ", "type the following text: ", "type the following: ", "type: "] where raw.lowercased().hasPrefix(lead) {
            return append(String(raw.dropFirst(lead.count)))
        }
        if raw.lowercased().hasPrefix("type ") { return append(String(raw.dropFirst(5))) }
        // The usual wake words can be part of a dictated sentence.
        // Leave dictation explicitly before routing an arbitrary command.
        if raw.lowercased().hasPrefix("command mode"), raw.count > 12 {
            let suffix = raw.dropFirst(12)
            if let separator = suffix.first, " ,:.".contains(separator) {
                let addressed = String(suffix.drop(while: { $0.isWhitespace || ",:.".contains($0) }))
                if addressed.isEmpty { active = false; return .paused }
                // Bare "command mode" can be the subject of a sentence.
                // Only reversible navigation or stop can leave dictation inline.
                switch IntentRouter.route(addressed) {
                case .direct(let actions) where actions.count == 1 && FollowUp(actions[0]) != nil:
                    active = false
                    return .command(addressed)
                case .stop:
                    active = false
                    return .command(addressed)
                default: return append(raw)
                }
            }
        }
        words = words.replacingOccurrences(of: #"^please,? |,? please$"#, with: "", options: .regularExpression)
        if Self.leave.match(words) != nil { active = false; return .paused }
        if Self.restore.match(words) != nil {
            words = words.contains("paragraph") ? "keep the original first paragraph" : "keep the original first sentence"
        }
        switch words {
        case "new line", "next line", "line break": return change(to: text + "\n")
        case "paragraph", "new paragraph", "next paragraph", "paragraph break": return change(to: text + "\n\n")
        case "undo the last revision", "let's undo that", "undo the last change", "undo the last thing", "scratch that", "undo that", "undo last edit", "undo", "restore the previous version",
             "go back to the previous version", "previous version":
            guard let prior = undo.popLast() else { return .problem("Nothing to undo in this draft.") }
            text = prior
            return .updated
        case "delete the last sentence", "delete last sentence", "remove the last sentence":
            guard let sentence = Self.lastSentence(text) else { return .unchanged }
            return change(to: String(text[..<sentence.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines))
        case "keep the original 1st sentence", "actually keep the original 1st sentence", "actually, keep the original 1st sentence", "keep the original first sentence", "actually keep the original first sentence", "actually, keep the original first sentence",
             "keep the first paragraph", "keep the original first paragraph":
            let paragraph = words.hasSuffix("paragraph")
            guard let original, let from = Self.firstPart(original, paragraph: paragraph),
                  let to = Self.firstPart(text, paragraph: paragraph) else {
                return .problem("There is no original version to restore.")
            }
            return change(to: text.replacingCharacters(in: to, with: original[from]))
        case "insert draft", "insert the draft", "insert my draft", "insert it here", "review draft", "finish dictation":
            guard !text.isEmpty else { return .problem("The draft is empty.") }
            active = false
            return .review
        case "save the draft for later", "keep the draft for later", "finish dictating", "stop dictating", "switch to command mode", "go back to command mode", "stop dictation", "end dictation", "pause dictation", "command mode", "leave it as a draft", "keep as draft":
            active = false
            return .paused
        case "discard my draft", "discard this draft": return .discard
        case "go to the next tab", "go to the previous tab", "switch to the next tab", "next tab", "switch to the previous tab", "previous tab":
            active = false
            return .command(words)
        case "publish", "publish it", "post it", "send it", "submit":
            return .problem("This is an unsent draft. Say Insert draft to review it.")
        case "": return .unchanged
        default: break
        }
        let leadIns = ["leave that", "keep that", "save that", "leave it", "leave this", "keep it", "keep this", "save it", "save this"]
        if let leave = leadIns.map({ $0 + " as a draft and " }).first(where: words.hasPrefix) {
            let tail = String(words.dropFirst(leave.count))
            if case .direct(let actions) = IntentRouter.route(tail), actions.count == 1,
               let action = actions.first {
                switch action {
                case .visit, .open, .navigate(.nextTab), .navigate(.previousTab):
                    active = false
                    return .command(tail)
                default: break
                }
            }
            return .problem("Say Command mode, then choose a destination.")
        }
        if Self.edit.match(IntentRouter.replyWords(words)) != nil {
            return text.isEmpty ? .problem("Dictate some text before asking for an edit.") : .revise(raw)
        }
        if let match = Self.replace.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
           let first = Range(match.range(at: 1), in: raw), let last = Range(match.range(at: 2), in: raw) {
            let fragment = String(raw[first])
            guard let range = Self.uniqueSpan(fragment, in: text) else {
                return .problem("Use a phrase that appears exactly once in this draft.")
            }
            var replacement = raw[last]
            if let end = replacement.last, ".!?".contains(end), range.upperBound < text.endIndex {
                replacement = replacement.dropLast()
            }
            guard !replacement.isEmpty else { return .problem("Please specify the new words.") }
            return change(to: text.replacingCharacters(in: range, with: replacement))
        }
        return append(raw)
    }

    /// Match a complete word or phrase, even when it also occurs inside
    /// another word. Refuse ambiguous replacements.
    private static func uniqueSpan(_ fragment: String, in text: String) -> Range<String.Index>? {
        let quoted = NSRegularExpression.escapedPattern(for: fragment)
        let boundary = #"[\p{L}\p{M}\p{N}_'’]"#
        let pattern = "(?<!" + boundary + ")" + quoted + "(?!" + boundary + ")"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        guard matches.count == 1, let match = matches.first else { return nil }
        return Range(match.range, in: text)
    }

    private mutating func append(_ words: String) -> Result {
        let space = text.last?.isWhitespace == false && words.first.map { !",.!?:;".contains($0) } == true
        return change(to: text + (space ? " " : "") + words)
    }

    #if os(Linux)
    // Corelibs Foundation lacks sentence enumeration. Use a limited boundary
    // rule for portable diagnostics. Apple builds retain native segmentation.
    private static func spans(_ text: String, paragraph: Bool) -> [Range<String.Index>] {
        let pattern = paragraph ? #"\S[^\r\n]*"# : #"\S[^\r\n]*?(?:[.!?]+[”’"]*(?=\s|$)|(?=[\r\n]|$))"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
    }
    #endif

    private static func firstPart(_ text: String, paragraph: Bool) -> Range<String.Index>? {
        #if os(Linux)
        return spans(text, paragraph: paragraph).first
        #else
        var match: Range<String.Index>?
        text.enumerateSubstrings(in: text.startIndex..., options: paragraph ? .byParagraphs : .bySentences) { _, range, _, stop in
            // Foundation can include trailing whitespace in a sentence.
            // Keep the destination's separator when restoring a shorter part.
            var end = range.upperBound
            while end > range.lowerBound, text[text.index(before: end)].isWhitespace {
                end = text.index(before: end)
            }
            if end > range.lowerBound {
                match = range.lowerBound..<end
                stop = true
            }
        }
        return match
        #endif
    }

    private static func lastSentence(_ text: String) -> Range<String.Index>? {
        #if os(Linux)
        return spans(text, paragraph: false).last
        #else
        var last: Range<String.Index>?
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { _, range, _, _ in last = range }
        return last
        #endif
    }
}
