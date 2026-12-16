/// A small grammar of complete, ordered phrases. Each argument is one
/// slot. Alternatives can be multiword. An empty alternative is optional.
/// Index only the possible first words, never the Cartesian product.
enum EnglishPatterns {
    struct Rule: Sendable {
        let action: Action
        let slots: [[[Substring]]]

        init(_ action: Action, _ forms: [String]) {
            self.action = action
            slots = forms.map { slot in
                slot.split(separator: "|", omittingEmptySubsequences: false).map { $0.split(separator: " ") }
            }
        }

        func matches(_ input: ArraySlice<Substring>, at i: Int = 0) -> Bool {
            guard i < slots.count else { return input.isEmpty }
            for form in slots[i] where input.starts(with: form) {
                if matches(input.dropFirst(form.count), at: i + 1) { return true }
            }
            return false
        }
    }

    static func index(_ rules: [Rule]) -> [Substring: [Rule]] {
        var index: [Substring: [Rule]] = [:]
        for rule in rules {
            for first in Set(rule.slots[0].compactMap(\.first)) { index[first, default: []].append(rule) }
        }
        return index
    }

    static func match(_ phrase: String) -> Action? {
        let words = phrase.split(separator: " ")
        guard let first = words.first, let candidates = LanguageCatalog.current?.patterns[first], words.count <= 20 else { return nil }
        var result: Action?
        for rule in candidates where rule.matches(words[...]) {
            if let result, result != rule.action { return nil }
            result = rule.action
        }
        return result
    }
}
