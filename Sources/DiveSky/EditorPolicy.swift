import Foundation

enum EditorPolicy {
    static func isEmpty(_ value: String?) -> Bool {
        guard let value else { return false }
        return ["", "\n", "\u{200B}"].contains(value)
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
