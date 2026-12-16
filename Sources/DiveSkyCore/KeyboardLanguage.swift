import Foundation

/// A keyboard request must consume the entire phrase. No user-supplied key
/// codes reach the event layer, including for spoken modifier sequences.
enum KeyboardLanguage {
    private static let chords: [String: Action] = [
        "cmd a": .shortcut(.selectAll), "cmd c": .shortcut(.copy), "cmd v": .shortcut(.paste),
        "cmd x": .shortcut(.cut), "cmd z": .shortcut(.undo), "cmd shift z": .shortcut(.redo),
        "cmd b": .shortcut(.bold), "cmd i": .shortcut(.italic), "cmd u": .shortcut(.underline),
        "cmd p": .shortcut(.print), "cmd s": .shortcut(.save), "cmd f": .navigate(.find),
        "cmd g": .shortcut(.nextMatch), "cmd shift g": .shortcut(.previousMatch),
        "cmd t": .shortcut(.newTab), "cmd shift t": .shortcut(.reopenTab),
        "cmd l": .shortcut(.address), "cmd r": .shortcut(.reload), "cmd d": .shortcut(.bookmark),
        "cmd n": .key(.newDocument), "cmd w": .key(.closeTab), "cmd m": .shortcut(.minimize),
        "cmd h": .shortcut(.hide), "cmd 0": .shortcut(.actualSize),
        "cmd plus": .shortcut(.zoomIn), "cmd minus": .shortcut(.zoomOut),
        "cmd left": .shortcut(.lineStart), "cmd right": .shortcut(.lineEnd),
        "option left": .shortcut(.previousWord), "option right": .shortcut(.nextWord),
        "shift left": .shortcut(.selectLeft), "shift right": .shortcut(.selectRight),
        "ctrl tab": .navigate(.nextTab), "ctrl shift tab": .navigate(.previousTab),
        "shift tab": .shortcut(.previousField), "cmd ctrl f": .shortcut(.fullScreen)
    ]

    private static let keys: [String: Action.Key] = CommandLanguage.aliases([
        (.enter, "return|enter|ввод|энтер|ентер|возврат|ret"),
        (.escape, "esc|escape|эскейп|ескейп|эскейп клавишу"),
        (.tab, "tab|таб|табы|табуляция|tabulator"),
        (.space, "space|space bar|spacebar|пробел|spacja|spację"),
        (.up, "up|вверх|w górę"), (.down, "down|вниз|w dół"),
        (.left, "left|влево|w lewo"), (.right, "right|вправо|w prawo")
    ])
    private static let modifiers: [String: String] = CommandLanguage.aliases([
        ("cmd", "command|команд|комманд|команда|cmd|команду"),
        ("ctrl", "control|ctrl|контрол|контроль"), ("shift", "shift|шифт"),
        ("option", "option|alt|альт|опшн")
    ])
    private static let press = WholePhrase(#"(?:press|hit|push|нажми|нажать|зажми|nacisnij|wcisnij)(?: the| на)?(?: key| клавишу| сочетание| klawisz)? (.+?)(?: key)?"#)
    private static let arrow = WholePhrase(#"(?:tap|hit|press|push) (?:the )?(up|down|left|right) arrow(?: key)?"#)
    private static let prefixed = WholePhrase(#"(?:(?:keyboard )?shortcut|сочетание клавиш|skrot) (.+)"#)

    static func looksLikeChord(_ words: String) -> Bool {
        let input = press.capture(words) ?? words
        guard let first = input.split(whereSeparator: { $0 == " " || $0 == "+" }).first else { return false }
        return words.hasPrefix("нажми клавишу ") || modifiers[String(first)] != nil || prefixed.match(words) != nil ||
            input.contains(where: { "⌘⇧⌥⌃".contains($0) }) || input.hasPrefix("клавишу ")
    }

    static func parse(_ words: String) -> Action? {
        guard words.utf8.count <= 256 else { return nil }
        if let action = LanguageCatalog.current?.shortcuts[words] { return action }
        if let direction = arrow.capture(words), let key = keys[direction] { return .key(key) }
        let key = press.capture(words) ?? prefixed.capture(words)
        if let key, let value = keys[key] { return .key(value) }
        var input = key ?? words
        guard input.count <= 90 else { return nil }
        if input.hasSuffix("++") { input = String(input.dropLast()) + "plus" }
        if input.hasSuffix("+-") { input = String(input.dropLast()) + "minus" }
        input = input.replacingOccurrences(of: "⌘", with: "cmd ")
            .replacingOccurrences(of: "⇧", with: "shift ").replacingOccurrences(of: "⌥", with: "option ")
            .replacingOccurrences(of: "⌃", with: "ctrl ").replacingOccurrences(of: "+", with: " ")
        var parts = input.split(separator: " ").map(String.init)
        guard (2...4).contains(parts.count), let last = parts.popLast() else { return nil }
        if let position = parts.firstIndex(where: { $0 == "plus" || $0 == "плюс" }) {
            guard position > 0 else { return nil }
            parts.remove(at: position)
        }
        let mods = parts.compactMap { modifiers[$0] }
        guard !mods.isEmpty, mods.count == parts.count, Set(mods).count == mods.count else { return nil }
        let order = ["cmd", "ctrl", "option", "shift"].filter(mods.contains)
        let keyName = ["си": "c", "ви": "v", "зет": "z", "эй": "a", "эф": "f", "zero": "0"][last] ?? last
        return chords[(order + [keyName]).joined(separator: " ")]
    }
}
