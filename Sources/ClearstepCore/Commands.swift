import Foundation

public enum Action: Equatable, Sendable {
    case open(String)
    case visit(URL)
    case pressText(String)
    case gesture(Gesture)
    case point(x: Int, y: Int)
    case press(String)
    case type(String)
    case key(Key)
    case scroll(Direction)
    case inspect
    case readWindow

    public var label: String {
        switch self {
        case .open(let name): "Open \(name)"
        case .visit(let url): "Open \(url.host ?? "website")"
        case .pressText(let name): "Click text \(name)"
        case .gesture(let gesture): gesture.label
        case .point(let x, let y): "Click at \(x), \(y)"
        case .press(let name): "Click \(name)"
        case .type(let text): "Type \(text.count) characters"
        case .key(let key): "Press \(key.rawValue)"
        case .scroll(let direction): "Scroll \(direction.rawValue)"
        case .inspect: "Show controls"
        case .readWindow: "Read window text"
        }
    }

    public enum Key: String, Sendable, CaseIterable {
        case tab, space, escape, up, down, left, right, enter
        case newDocument = "new document"
        case closeTab = "close tab"
        case goBack = "go back"
    }

    public enum Direction: String, Sendable {
        case up, down
    }
}

public enum CommandParser {
    public static let maxInputLength = 4000

    public static func readOnly(_ text: String) -> Bool {
        let phrase = ControlMatcher.normalize(text)
        return phrase.hasSuffix("?") || ["ask ", "what ", "which ", "where ", "describe ", "explain ",
            "summarize ", "что ", "где ", "какой ", "опиши ", "объясни "].contains(where: phrase.hasPrefix)
    }

    public static func parse(_ raw: String) -> Action? {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, input.count <= maxInputLength else { return nil }
        switch ControlMatcher.normalize(input) {
        case "show controls", "inspect", "покажи элементы": return .inspect
        case "read window", "прочитай окно": return .readWindow
        case "new document", "новый документ": return .key(.newDocument)
        case "close tab", "закрой вкладку": return .key(.closeTab)
        case "go back", "назад": return .key(.goBack)
        case "open github", "open git hub", "открой github": return website("github.com").map(Action.visit)
        case "open twitter", "open x", "открой твиттер": return website("x.com/home").map(Action.visit)
        case "open instagram", "открой инстаграм": return website("www.instagram.com").map(Action.visit)
        case "open linkedin", "open linked in", "открой linkedin": return website("www.linkedin.com/feed/").map(Action.visit)
        case "open 2048", "open 20 48", "open twenty forty eight", "open twenty forty-eight", "open 2,048", "открой 2048": return website("play2048.co").map(Action.visit)
        case "scroll up", "прокрути вверх": return .scroll(.up)
        case "scroll down", "прокрути вниз": return .scroll(.down)
        default: break
        }
        let verbs: [(String, (String) -> Action?)] = [
            ("open ", open), ("открой ", open), ("go to ", { website($0).map(Action.visit) }),
            ("click text ", { .pressText($0) }), ("нажми текст ", { .pressText($0) }),
            ("click ", { .press($0) }), ("нажми ", { .press($0) }),
            ("type ", { .type($0) }), ("напечатай ", { .type($0) }),
            ("press ", { key(named: $0).map(Action.key) }),
        ]
        for (prefix, build) in verbs where input.lowercased().hasPrefix(prefix) {
            let argument = input.dropFirst(prefix.count).trimmingCharacters(in: .whitespacesAndNewlines)
            if !argument.isEmpty { return build(argument) }
        }
        return nil
    }


    /// Speech may supply neither punctuation nor clause boundaries. Reject a
    /// whole sequence if a single word is unaccounted for.
    public static func directions(_ raw: String) -> [Action]? {
        guard raw.count <= maxInputLength else { return nil }
        let tokens = ControlMatcher.normalize(raw)
            .split(whereSeparator: { " ,.?!".contains($0) }).map(String.init)
        var words = tokens[...]
        var result: [Action] = []
        let joins = ["and", "then", "и", "затем", "потом"]
        while !words.isEmpty {
            if !result.isEmpty, let word = words.first, joins.contains(word) {
                words.removeFirst()
                if word == "and", words.first == "then" { words.removeFirst() }
                if word == "и", words.first == "затем" { words.removeFirst() }
            }
            if let first = words.first, ["go", "move", "press", "tap", "давай", "нажми"].contains(first) {
                words.removeFirst()
            }
            if words.starts(with: ["to", "the"]) { words.removeFirst(2) }
            if words.first == "arrow" { words.removeFirst() }
            guard let name = words.popFirst(), let key = directionNames[name] else { return nil }
            if words.first == "arrow" { words.removeFirst() }
            var count = 1
            if words.first == "twice" || words.first == "дважды" {
                words.removeFirst()
                count = 2
            } else if words.count >= 2 {
                switch words.prefix(2).joined(separator: " ") {
                case "two times", "2 times", "два раза", "2 раза": count = 2
                case "three times", "3 times", "три раза", "3 раза": count = 3
                case "four times", "4 times", "четыре раза", "4 раза": count = 4
                default: break
                }
                if count > 1 { words.removeFirst(2) }
            }
            guard result.count + count <= 12 else { return nil }
            result += Array(repeating: .key(key), count: count)
        }
        return result.isEmpty ? nil : result
    }

    /// Keep dictated text literal. A clause after a typing verb belongs to
    /// the text, even when it contains a word such as “then”.
    public static func actions(_ raw: String, spoken: Bool = false) -> [Action]? {
        guard raw.count <= maxInputLength else { return nil }
        var rest = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var actions: [Action] = []
        while !rest.isEmpty {
            if case .type(let text) = parse(rest) {
                actions.append(.type(text))
                break
            }
            let phrase = spoken ? rest.trimmingCharacters(in: CharacterSet(charactersIn: ".!?, ")) : rest
            if let keys = spoken ? spokenDirections(phrase) : directions(phrase) {
                actions += keys
                break
            }
            let separator = rest.range(of: #",?\s+(?:(?:and )?then|(?:и )?затем|потом)\s+"#,
                                       options: [.regularExpression, .caseInsensitive])
            let clause = separator.map { String(rest[..<$0.lowerBound]) } ?? phrase
            guard let action = parse(clause) else { return nil }
            // URLs and launches are supported only at the start of a workflow.
            switch action {
            case .visit, .open:
                guard actions.isEmpty else { return nil }
            default: break
            }
            actions.append(action)
            guard let separator else { break }
            guard actions.count < 12 else { return nil }
            rest = String(rest[separator.upperBound...])
        }
        return (1...12).contains(actions.count) ? actions : nil
    }

    /// Correct two common English homophones only inside an otherwise
    /// complete movement sequence. Never rewrite a URL or dictated text.
    public static func spokenDirections(_ raw: String) -> [Action]? {
        if let moves = directions(raw) { return moves }
        guard raw.count <= maxInputLength else { return nil }
        var words = ControlMatcher.normalize(raw).split(whereSeparator: { " ,.?!".contains($0) }).map(String.init)
        guard words.count >= 2 else { return nil }
        if words.first == "write", words.count >= 3, directionNames[words[1]] != nil {
            words[0] = "right"
        }
        for index in 1..<(words.count - 1) where words[index] == "end" &&
            directionNames[words[index - 1]] != nil && directionNames[words[index + 1]] != nil {
            words[index] = "then"
        }
        guard let moves = directions(words.joined(separator: " ")), moves.count >= 3 else { return nil }
        return moves
    }

    private static let directionNames: [String: Action.Key] = [
        "up": .up, "down": .down, "left": .left, "right": .right,
        "вверх": .up, "вниз": .down, "влево": .left, "вправо": .right,
    ]

    private static func open(_ input: String) -> Action? {
        website(input).map(Action.visit) ?? .open(input)
    }

    private static func website(_ raw: String) -> URL? {
        let input = raw.replacingOccurrences(of: " dot ", with: ".", options: .caseInsensitive)
            .replacingOccurrences(of: " точка ", with: ".", options: .caseInsensitive)
        guard !input.isEmpty, !input.contains(where: \.isWhitespace) else { return nil }
        let address = input.contains("://") ? input : "https://\(input)"
        guard let parts = URLComponents(string: address),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              let host = parts.host, !host.isEmpty, (input.contains("://") || host.contains(".")),
              parts.user == nil, parts.password == nil else { return nil }
        return parts.url
    }

    public static func key(named name: String) -> Action.Key? {
        let value = normalizeKey(name)
        return Action.Key(rawValue: value)
    }

    private static func normalizeKey(_ name: String) -> String {
        switch ControlMatcher.normalize(name) {
        case "return": "enter"
        case "esc": "escape"
        default: ControlMatcher.normalize(name)
        }
    }
}

public struct Control: Equatable, Sendable, Identifiable {
    public let id: Int
    public let role: String
    public let name: String
    public let enabled: Bool

    public init(id: Int, role: String, name: String, enabled: Bool = true) {
        self.id = id
        self.role = role
        self.name = name
        self.enabled = enabled
    }
}

public enum Match: Equatable, Sendable {
    case found(Control)
    case missing
    case ambiguous([Control])
}

public enum ControlMatcher {
    public static func normalize(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                      locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    public static func match(_ query: String, among controls: [Control]) -> Match {
        if query.hasPrefix("#"), let id = Int(query.dropFirst()) {
            return controls.first(where: { $0.id == id && $0.enabled }).map(Match.found) ?? .missing
        }
        let wanted = normalize(query)
        guard !wanted.isEmpty else { return .missing }
        var exact: [Control] = []
        var partial: [Control] = []
        for control in controls where control.enabled {
            let name = normalize(control.name)
            if name == wanted {
                exact.append(control)
            } else if exact.isEmpty && name.contains(wanted) {
                partial.append(control)
            }
        }
        let matches = exact.isEmpty ? partial : exact
        if let match = matches.first, matches.count == 1 { return .found(match) }
        return matches.isEmpty ? .missing : .ambiguous(matches)
    }
}

public enum ActionReview {
    public static func needsApproval(_ action: Action, planned: Bool) -> Bool {
        guard planned else { return false }
        switch action {
        case .type, .key: return true
        case .press, .pressText, .point, .gesture:
            // A model proposing a click cannot know what arbitrary UI will do.
            // Review the actual element and app immediately before execution.
            return true
        case .open, .visit, .scroll, .inspect, .readWindow: return false
        }
    }
}
