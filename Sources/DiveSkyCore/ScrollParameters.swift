/// Quantities are removed before classification. Reject conflicting
/// measures and malformed numbers instead of matching a shorter prefix.
struct ScrollParameters {
    let count: Int
    let pixels: Int?
    let pages: Bool

    private static let units: Set<String> = ["px", "pixel", "pixels", "пиксель", "пикселей", "пикселя", "pikseli", "piksele", "piksel"]
    private static let tens = ["twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
                                "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90]
    private static let teens = ["thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    private static let hundreds = ["сто": 100, "двести": 200, "триста": 300, "четыреста": 400, "пятьсот": 500,
                                   "sto": 100, "dwiescie": 200, "trzysta": 300, "czterysta": 400, "piecset": 500]

    private static func cardinal(_ phrase: ArraySlice<String>) -> Int? {
        guard let first = phrase.first else { return nil }
        if phrase.count == 1, let value = Int(first), first.allSatisfy(\.isNumber) { return value }
        if phrase.count == 1, let value = hundreds[first] { return value }
        var words = phrase.flatMap { $0.split(separator: "-", omittingEmptySubsequences: false).map(String.init) }[...]
        func small(_ word: String) -> Int? {
            guard !["once", "twice", "thrice"].contains(word) else { return nil }
            return CommandLanguage.numbers[word]
        }
        var amount = 0
        for (unit, multiplier) in [("thousand", 1000), ("hundred", 100)] {
            if words.count >= 2, words.dropFirst().first == unit, let word = words.first,
               let digit = word == "a" ? 1 : small(word), digit <= 9 {
                amount += digit * multiplier
                words = words.dropFirst(2)
            }
        }
        if amount > 0, words.first == "and", words.count > 1 { words = words.dropFirst() }
        if words.isEmpty { return amount }
        if let word = words.first, let ten = tens[word] {
            amount += ten
            words = words.dropFirst()
            if words.isEmpty { return amount }
            guard words.count == 1, let word = words.first, let digit = small(word), digit <= 9 else { return nil }
            return amount + digit
        }
        guard words.count == 1, let word = words.first else { return nil }
        if let i = teens.firstIndex(of: word) { return amount + 13 + i }
        return small(word).map { amount + $0 }
    }

    init?(_ words: inout [String]) {
        let initialCount = words.count
        guard let repetitions = CommandLanguage.repeats(&words) else { return nil }
        let repeated = words.count != initialCount
        var distance: Int?
        var pageCount: Int?
        if let i = words.firstIndex(where: { $0.hasSuffix("px") && $0 != "px" }) {
            words[i] = String(words[i].dropLast(2))
            words.insert("px", at: i + 1)
        }
        if let i = words.firstIndex(where: Self.units.contains) {
            guard i > 0 else { return nil }
            for start in max(0, i - 8)..<i {
                guard let value = Self.cardinal(words[start..<i]) else { continue }
                guard (1...3000).contains(value), value * repetitions <= 6000 else { return nil }
                distance = value
                words.removeSubrange(start...i)
                break
            }
            guard distance != nil else { return nil }
        }
        if let i = words.firstIndex(of: "full"), i + 1 < words.count,
           ["page", "pages"].contains(words[i + 1]) { words.remove(at: i) }
        if let i = words.firstIndex(where: { $0 == "pages" || $0 == "page" }), i > 0,
           let value = CommandLanguage.number(words[i - 1]) {
            guard !repeated, distance == nil, CommandLanguage.repetitions.contains(value) else { return nil }
            pageCount = value
            words.remove(at: i - 1)
        }
        count = pageCount ?? repetitions
        pixels = distance
        pages = pageCount != nil
    }
}
