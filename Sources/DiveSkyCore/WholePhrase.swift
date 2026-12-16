import Foundation

/// A compiled, full-string rule. Patterns are source constants and cannot
/// be supplied by commands, window text or a model.
struct WholePhrase: Sendable {
    private let regex: NSRegularExpression

    init(_ pattern: StaticString) {
        do {
            regex = try NSRegularExpression(pattern: #"\A(?:"# + pattern.description + #")\z"#)
        } catch {
            preconditionFailure("Invalid phrase rule \(pattern)")
        }
    }

    func match(_ phrase: String) -> NSTextCheckingResult? {
        regex.firstMatch(in: phrase, range: NSRange(phrase.startIndex..., in: phrase))
    }

    func capture(_ phrase: String, index: Int = 1) -> String? {
        guard let result = match(phrase), index < result.numberOfRanges,
              let range = Range(result.range(at: index), in: phrase) else { return nil }
        return String(phrase[range])
    }
}
