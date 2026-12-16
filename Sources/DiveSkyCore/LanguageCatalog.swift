import Foundation

/// One immutable snapshot. Production builds embed the reviewed files in
/// the executable. No commands are loaded from user input or the network.
struct LanguageCatalog: Sendable {
    enum Scoped: String, Sendable { case musicSearch, musicHome, search }

    enum Edit: String, CaseIterable, Sendable {
        case line, paragraph, undo, deleteSentence, restore, review, pause, discard, blocked
    }

    struct Speech: Decodable, Sendable {
        let shared: [String]
        let hints: [String: [String]]
        let repairs: [String: [String]]
    }

    private typealias Phrases = [String: [String]]
    private struct Commands: Decodable {
        let shortcuts, common, surfacePhrases, scoped: Phrases
    }
    private struct NavigationWords: Decodable {
        let features, replies: Phrases
    }
    private struct Surface: Decodable {
        let labels: [String]
        let phrases, destinations: [String]?
    }
    private struct Grammar: Decodable {
        struct Pattern: Decodable {
            let action: String
            let slots: [String]
        }
        let groups: [String: String]
        let rules: [Pattern]
    }

    enum File: String, CaseIterable {
        case patterns, phrases, surfaces, speech, dictation, navigation

        func read() throws -> Data {
            #if SWIFT_PACKAGE
            switch self {
            case .navigation: Data(PackageResources.navigation_json)
            case .patterns: Data(PackageResources.patterns_json)
            case .phrases: Data(PackageResources.phrases_json)
            case .surfaces: Data(PackageResources.surfaces_json)
            case .speech: Data(PackageResources.speech_json)
            case .dictation: Data(PackageResources.dictation_json)
            }
            #else
            // Standalone swiftc evaluators compile the source tree directly.
            let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            return try Data(contentsOf: folder.appendingPathComponent("Language/\(rawValue).json"))
            #endif
        }
    }

    struct Invalid: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    static let current = try? LanguageCatalog()
    let patterns: [Substring: [EnglishPatterns.Rule]]
    let shortcuts, common, surfacePhrases: [String: Action]
    let labels: [SurfaceIntent: [String]]
    let destinations: [String: SurfaceIntent]
    let speech: Speech
    let repairs: [String: String]
    let scoped: [String: Scoped]
    let features: [String: NavigationClassifier.Feature]
    let replies: [String: NavigationReply]
    let edits: [String: Edit]

    init(read: (File) throws -> Data = { try $0.read() }) throws {
        func decode<T: Decodable>(_ file: File) throws -> T {
            do { return try JSONDecoder().decode(T.self, from: read(file)) }
            catch { throw Invalid("\(file.rawValue).json: \(error)") }
        }
        let grammar: Grammar = try decode(.patterns)
        patterns = EnglishPatterns.index(try Self.compile(grammar))
        let commands: Commands = try decode(.phrases)
        shortcuts = try Self.index(commands.shortcuts, resolve: Self.action)
        common = try Self.index(commands.common, resolve: Self.action)

        scoped = try Self.index(commands.scoped) { id in
            guard let scope = Scoped(rawValue: id) else { throw Invalid("Unknown scope: \(id)") }
            return scope
        }

        let navigation: NavigationWords = try decode(.navigation)
        features = try Self.index(navigation.features) { id in
            guard let feature = NavigationClassifier.Feature(rawValue: id) else {
                throw Invalid("Unknown navigation concept: \(id)")
            }
            return feature
        }
        guard !features.keys.contains(where: { $0.contains(" ") }) else {
            throw Invalid("Navigation features must be single words")
        }
        replies = try Self.index(navigation.replies) { id in
            switch id {
            case "repeatStep": return .repeatStep
            case "reverse": return .reverse
            case "small": return .resize(.small)
            case "half": return .resize(.half)
            case "continueScroll": return .continueScroll
            default: throw Invalid("Unknown reply: \(id)")
            }
        }

        let surfaces: [String: Surface] = try decode(.surfaces)
        var controls: [SurfaceIntent: [String]] = [:]
        var phrases = commands.surfacePhrases
        var nouns: Phrases = [:]
        for (name, surface) in surfaces {
            let id = "surface." + name
            guard case .surface(let intent) = try Self.action(id), phrases[id] == nil else {
                throw Invalid("Invalid surface: \(name)")
            }
            guard Set(surface.labels).count == surface.labels.count else { throw Invalid("Duplicate label: \(id)") }
            controls[intent] = try surface.labels.map { try Self.clean($0, normalize: false) }
            phrases[id] = surface.phrases
            nouns[id] = surface.destinations
        }
        guard controls.count == SurfaceIntent.allCases.count else { throw Invalid("Missing surface") }
        labels = controls
        surfacePhrases = try Self.index(phrases, resolve: Self.action)
        destinations = try Self.index(nouns) { id in
            guard case .surface(let intent) = try Self.action(id) else { throw Invalid(id) }
            return intent
        }

        speech = try decode(.speech)
        for locale in ["en", "ru", "pl"] where speech.hints[locale]?.isEmpty != false {
            throw Invalid("Missing speech hints: \(locale)")
        }
        for (locale, words) in speech.hints {
            let hints = words + speech.shared
            guard hints.count <= 95, hints.allSatisfy({ !$0.isEmpty }) else { throw Invalid("Invalid hints: \(locale)") }
        }
        repairs = try Self.index(speech.repairs) { name in
            guard name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == " " }), !name.isEmpty else {
                throw Invalid("Invalid spoken destination: \(name)")
            }
            return name
        }
        edits = try Self.index(decode(.dictation)) { id in
            guard let edit = Edit(rawValue: id) else { throw Invalid("Unknown edit: \(id)") }
            return edit
        }
        guard Set(edits.values) == Set(Edit.allCases) else { throw Invalid("Missing dictation operation") }
        try validateAliases()
    }

    private func validateAliases() throws {
        var seen = Set<String>()
        func checkAlias(_ phrase: String, action: Action?) throws {
            guard seen.insert(phrase).inserted else { throw Invalid("Conflicting command: \(phrase)") }
            let words = phrase.split(separator: " ")
            guard let first = words.first, let candidates = patterns[first] else { return }
            for rule in candidates where rule.action != action && rule.matches(words[...]) {
                throw Invalid("Pattern conflicts with command: \(phrase)")
            }
        }
        for table in [shortcuts, common, surfacePhrases] {
            for (phrase, action) in table { try checkAlias(phrase, action: action) }
        }
        for phrase in scoped.keys { try checkAlias(phrase, action: nil) }
        for phrase in replies.keys { try checkAlias(phrase, action: nil) }
    }

    private static func clean(_ text: String, normalize: Bool = true) throws -> String {
        guard !text.isEmpty, text == CommandParser.canonical(text) else {
            throw Invalid("Expected lowercase words with single spaces: '\(text)'")
        }
        return normalize ? CommandLanguage.normalize(text) : text
    }

    private static func index<T>(_ groups: Phrases, resolve: (String) throws -> T) throws -> [String: T] {
        var table: [String: T] = [:]
        for (id, aliases) in groups {
            let value = try resolve(id)
            guard !aliases.isEmpty else { throw Invalid("No aliases for \(id)") }
            for alias in aliases {
                let key = try clean(alias)
                guard table.updateValue(value, forKey: key) == nil else { throw Invalid("Duplicate phrase: \(key)") }
            }
        }
        return table
    }

    private static func compile(_ grammar: Grammar) throws -> [EnglishPatterns.Rule] {
        guard !grammar.rules.isEmpty else { throw Invalid("No command patterns") }
        var seen = Set<[String]>()
        return try grammar.rules.map { rule in
            guard (1...12).contains(rule.slots.count) else { throw Invalid("Invalid slots: \(rule.action)") }
            let slots = try rule.slots.enumerated().map { index, slot -> String in
                let alternatives: String
                if slot.hasPrefix("$") {
                    guard let group = grammar.groups[String(slot.dropFirst())] else { throw Invalid("Unknown group: \(slot)") }
                    alternatives = group
                } else { alternatives = slot }
                let forms = alternatives.components(separatedBy: "|")
                guard !alternatives.isEmpty, index > 0 || !forms.contains("") else {
                    throw Invalid("Empty required slot: \(rule.action)")
                }
                return try forms.map { $0.isEmpty ? "" : try clean($0) }.joined(separator: "|")
            }
            guard seen.insert(slots).inserted else { throw Invalid("Duplicate pattern: \(rule.action)") }
            return EnglishPatterns.Rule(try action(rule.action), slots)
        }
    }

    private static func action(_ id: String) throws -> Action {
        guard let value = allowed[id] else { throw Invalid("Unknown action: \(id)") }
        return value
    }
}
