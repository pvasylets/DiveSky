import Foundation

/// A comparison of literal numeric strings, not a fact checker. Preserve
/// punctuation so that 10:30, 10.30 and 1030 remain separate suggestions.
public enum DraftReview {
    private static let number = try! NSRegularExpression(pattern: #"\p{Nd}+(?:[:.,/–-]\p{Nd}+)*%?"#)

    public static func newNumbers(in draft: String, comparedWith request: String) -> [String] {
        var seen = Set(numbers(in: request))
        return numbers(in: draft).filter { seen.insert($0).inserted }
    }

    private static func numbers(in text: String) -> [String] {
        number.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }
}
