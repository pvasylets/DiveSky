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
    case scrollBy(Direction, ScrollAmount)
    case shortcut(Shortcut)
    case navigate(Navigation)
    case inspect
    case surface(SurfaceIntent)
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
        case .scrollBy(let direction, let amount): "Scroll \(direction.rawValue) \(amount.label)"
        case .shortcut(let command): command.rawValue
        case .navigate(let navigation): navigation.rawValue
        case .surface(let intent): intent.rawValue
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

    // Preserve letters such as й when matching commands. Diacritic folding
    // remains useful when searching user-visible control labels.
    static func canonical(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    public static func readOnly(_ text: String) -> Bool {
        IntentRouter.question(text) || canonical(text).hasSuffix("?")
    }

    static func explicitQuestion(_ text: String) -> Bool {
        let phrase = canonical(text)
        return ["ask ", "what ", "which ", "where ", "describe ", "explain ", "how ", "when ", "who ", "should ", "is there ", "can i ", "could i ", "tell me ", "why ",
                "summarize ", "что ", "где ", "какой ", "какая ", "какие ", "сколько ", "опиши ",
                "объясни ", "расскажи ", "co ", "gdzie ", "jaki ", "jaka ", "jakie ", "ile ",
                "dlaczego ", "opisz ", "wyjaśnij ", "wyjasnij ", "podsumuj "].contains(where: phrase.hasPrefix)
    }

    public static func parse(_ raw: String) -> Action? {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, input.count <= maxInputLength else { return nil }
        switch canonical(input) {
        case "show controls", "inspect", "покажи элементы": return .inspect
        case "read window", "прочитай окно": return .readWindow
        case "new document", "новый документ": return .key(.newDocument)
        case "close tab", "закрой вкладку": return .key(.closeTab)
        case "go back", "назад": return .key(.goBack)
        case "open github", "open git hub", "open гитхаб", "открой гитхаб", "открой github": return website("github.com").map(Action.visit)
        case "open twitter", "open x", "open твиттер", "открой твиттер": return website("x.com/home").map(Action.visit)
        case "open instagram", "open инстаграм", "open инста", "открой инстаграм": return website("www.instagram.com").map(Action.visit)
        case "open linkedin", "open linked in", "open линкедин", "открой linkedin", "открой линкедин": return website("www.linkedin.com/feed/").map(Action.visit)
        case "open google docs": return website("docs.google.com/document/").map(Action.visit)
        case "open play 2048", "open 2048", "open 20 48", "open twenty forty eight", "open twenty forty-eight", "open 2,048", "открой 2048": return website("play2048.co").map(Action.visit)
        case "scroll up", "прокрути вверх": return .scroll(.up)
        case "scroll down", "прокрути вниз": return .scroll(.down)
        default: break
        }
        let verbs: [(String, (String) -> Action?)] = [
            ("open ", open), ("открой ", open), ("go to ", { website($0).map(Action.visit) }),
            ("click text field ", { .press("field " + $0) }),
            ("click text box ", { .press("field " + $0) }),
            ("click text ", { .pressText($0) }), ("нажми текст ", { .pressText($0) }),
            ("click ", { .press($0) }), ("нажми ", { .press($0) }),
            ("kliknij ", { .press($0) }), ("tap ", { .press($0) }), ("кликни ", { .press($0) }),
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
        let phrase = canonical(raw)
        var tokens = phrase.split(whereSeparator: { " ,.?!".contains($0) }).map(String.init)
        if let first = tokens.first, CommandLanguage.number(first) != nil {
            guard let count = CommandLanguage.repeats(&tokens), tokens.count == 1,
                  let name = tokens.first, let key = directionNames[name] else { return nil }
            return Array(repeating: .key(key), count: count)
        }
        var words = tokens[...]
        var result: [Action] = []
        let joins = ["and", "then", "и", "затем", "потом", "i", "potem", "następnie"]
        while !words.isEmpty {
            if !result.isEmpty, let word = words.first, joins.contains(word) {
                words.removeFirst()
                if word == "and", words.first == "then" { words.removeFirst() }
                if word == "и", words.first == "затем" { words.removeFirst() }
            }
            if let first = words.first, ["go", "move", "press", "tap", "давай", "нажми", "двигай", "przesuń", "naciśnij"].contains(first) {
                words.removeFirst()
            }
            if words.starts(with: ["to", "the"]) { words.removeFirst(2) }
            if words.first == "w" { words.removeFirst() }
            if ["arrow", "стрелку", "стрелка", "strzałka"].contains(words.first ?? "") { words.removeFirst() }
            guard let name = words.popFirst(), let key = directionNames[name] else { return nil }
            if words.first == "arrow" { words.removeFirst() }
            var count = 1
            if let word = words.first, ["twice","дважды","трижды","thrice","dwukrotnie"].contains(word) {
                words.removeFirst()
                count = CommandLanguage.numbers[word] ?? 1
            } else if words.count >= 2, let value = words.first.flatMap(CommandLanguage.number),
                      ["times","time","раз","раза","razy","raz"].contains(words[words.index(after: words.startIndex)]) {
                guard CommandLanguage.repetitions.contains(value) else { return nil }
                count = value
                words.removeFirst(2)
            }
            guard result.count + count <= 12 else { return nil }
            result += Array(repeating: .key(key), count: count)
        }
        return result.isEmpty ? nil : result
    }

    public static func actions(_ raw: String, spoken: Bool = false) -> [Action]? {
        guard case .direct(let actions) = IntentRouter.route(raw, spoken: spoken) else { return nil }
        return actions
    }

    /// Correct two common English homophones only inside an otherwise
    /// complete movement sequence. Never rewrite a URL or dictated text.
    public static func spokenDirections(_ raw: String) -> [Action]? {
        if let moves = directions(raw) { return moves }
        guard raw.count <= maxInputLength else { return nil }
        var words = canonical(raw).split(whereSeparator: { " ,.?!".contains($0) }).map(String.init)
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
        "lewo": .left, "prawo": .right, "górę": .up, "gore": .up, "dół": .down, "dol": .down,
    ]

    private static func open(_ input: String) -> Action? {
        switch CommandLanguage.normalize(canonical(input)) {
        case "инсту", "инста", "инстаграмм", "insta", "instagramie": return website("www.instagram.com").map(Action.visit)
        case "kalendarz", "календарик": return .open("Calendar")
        case "muzyka", "музыка": return .open("Music")
        case "notatki": return .open("Notes")
        case "poczta": return .open("Mail")
        case "kalkulator": return .open("Calculator")
        case "mapy": return .open("Maps")
        case "przypomnienia": return .open("Reminders")
        case "спотифаи", "спотифай": return .open("Spotify")
        case "ютуб", "ютюб", "youtube", "you tube": return website("www.youtube.com").map(Action.visit)
        case "google", "гугл": return website("www.google.com").map(Action.visit)
        case "reddit", "реддит": return website("www.reddit.com").map(Action.visit)
        case "gmail", "джимейл": return website("mail.google.com").map(Action.visit)
        default: break
        }
        if let site = website(input) { return .visit(site) }
        guard !input.contains("://"), !input.contains("/"), !input.contains("@") else { return nil }
        return .open(input)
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
        switch canonical(name) {
        case "return": "enter"
        case "esc": "escape"
        default: canonical(name)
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
    public static func sensitive(_ name: String) -> Bool {
        let terms = Set(name.lowercased().split { !$0.isLetter })
        return !terms.isDisjoint(with: ["send", "share", "post", "publish", "submit", "delete", "remove",
            "buy", "purchase", "pay", "transfer", "confirm", "subscribe", "follow", "connect", "like",
            "repost", "retweet", "tweet", "discard", "deactivate", "block", "unblock", "unfollow",
            "unsubscribe", "reply", "forward", "comment", "invite", "approve", "accept", "reject",
            "unlike", "report", "disconnect", "upload", "erase", "overwrite", "checkout", "order",
            "отправить", "опубликовать", "удалить", "wyślij", "opublikuj", "usuń"])
    }

    /// Unknown button labels and non-English verbs must not evade review.
    /// Focusing a text field remains direct. Site navigation is separately
    /// resolved through the restricted set of surface intents.
    public static func reviewsControl(_ control: Control) -> Bool {
        !["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"].contains(control.role)
            || sensitive(control.name)
    }

    public static func needsApproval(_ action: Action, planned: Bool) -> Bool {
        if case .shortcut(let command) = action { return planned || command.review }
        if action == .key(.enter) || action == .key(.space) { return true }
        if case .pressText = action { return true }
        if case .press(let name) = action, sensitive(name) { return true }
        guard planned else { return false }
        switch action {
        case .type, .key, .navigate, .scroll, .scrollBy, .shortcut: return true
        case .press, .pressText, .point, .gesture:
            // A model proposing a click cannot know what arbitrary UI will do.
            // Review the actual element and app immediately before execution.
            return true
        case .open, .visit, .inspect, .readWindow, .surface: return false
        }
    }
}
