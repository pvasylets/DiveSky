import Foundation

enum EditorPolicy {
    static func isEmpty(_ value: String?) -> Bool {
        guard let value else { return false }
        return ["", "\n", "\u{200B}"].contains(value)
    }

    /// Nonempty text must survive insertion intact. Reject selected text,
    /// invalid UTF-16 boundaries and unexpected changes elsewhere in the field.
    static func expectedValue(before: String, caret: Int?, inserting text: String) -> String? {
        if isEmpty(before) { return text }
        guard let caret, (0...before.utf16.count).contains(caret),
              let position = before.utf16.index(before.utf16.startIndex, offsetBy: caret, limitedBy: before.utf16.endIndex),
              let index = String.Index(position, within: before),
              index.utf16Offset(in: before) == caret else { return nil }
        return before.replacingCharacters(in: index..<index, with: text)
    }

    static func composer(_ name: String) -> Bool {
        let label = name.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .…"))
        return ["share your thoughts", "what do you want to talk about?", "what's happening?", "post text",
                "write a post", "post body", "post content", "post editor"].contains(label)
    }

    static func isLocation(_ name: String) -> Bool {
        ["панель адреси", "поле адреси", "address and search bar", "address bar", "address field",
         "address and search field", "адресний рядок", "адресная строка", "адреса та пошук",
         "адресний рядок і пошук", "smart search field", "search or enter website name"].contains(name.lowercased())
    }
}
