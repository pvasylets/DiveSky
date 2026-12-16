import Foundation

public enum Route: Equatable, Sendable {
    case direct([Action])
    case followUp(Action)
    case choose(Int)
    case clarify(String)
    case plan
    case stop
}

/// The same entry point receives typed commands and finalized transcripts.
/// A direct route must account for the entire input before dispatch begins.
public enum IntentRouter {
    private static let separator = expression(#",?\s+(?:(?:and )?then|(?:и )?(?:затем|потом)|а потом|а дальше)\s+"#)
    private static let prefix = expression(#"^(?:(?:please|could you|would you|can you|will you|i'd like to|i want to|пожалуйста|давай|можешь(?: ли ты)?|можно|а теперь|теперь|хочу|не мог бы ты),?\s+)+"#)
    private static let suffix = expression(#"(?:,?\s+(?:please|пожалуйста))?[.!?, ]+$|,?\s+(?:please|пожалуйста)$"#)
    private static let ambiguous = expression(#"(?:^|\s)(?:or|или|не|нет|don['’]t|do not|never|instead of|кроме|кроме как)(?:\s|$)"#)
    private static let launch = expression(#"^(?:open(?: up)?|launch|start|show(?: me)?|bring up|take me to|switch to|go to|открой(?:-ка)?|открыть|покажи(?:-ка)?|показать|запусти|запустить|перейди (?:в|на)|переключись на|посмотреть)(?:\s+(?:my|the|мне|мой))?\s+"#)
    private static let unnamed = WholePhrase(#"(?:click|tap|нажми|кликни)(?: on| на)?(?: the)? (?:link|button|field|кнопку|ссылку|поле|это|it|that|there)"#)
    private static let typing = expression(#"^(?:type|напечатай|введи|вставь текст)\s+"#)
    private static let pageQuery = expression(#"^(?:find (?:on (?:this|the) page|in this window)|найди (?:на (?:этой )?странице|в (?:этом )?окне))\s*[:：]?\s+"#)
    private static let pageSuffix = expression(#"^find\s+(.+)\s+on (?:the|this) page$"#)
    private static let ordinal = WholePhrase(#"(?:(?:choose|pick|выбери|выбираю) )?(?:the )?([a-zа-яё]+)(?: one| option| вариант)?"#)
    private static let numbered = WholePhrase(#"(?:option|number|номер|вариант) ([0-9]{1,3})"#)
    private static let ask = Route.clarify("Please specify one unambiguous action and its target.")

    /// Composition requests supply a brief. They never authorize a click,
    /// key press or submission, even when the brief contains such verbs.
    public static func isDraft(_ text: String) -> Bool {
        let request = removing(prefix, from: text.trimmingCharacters(in: .whitespacesAndNewlines))
        let words = CommandParser.canonical(request)
        return ["draft ", "compose ", "write ", "напиши ", "составь ", "сочини "].contains(where: words.hasPrefix)
    }

    public static func route(_ raw: String, bundle: String? = nil, previous: FollowUp? = nil,
                             spoken: Bool = false) -> Route {
        var rest = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rest.isEmpty, rest.count <= CommandParser.maxInputLength else { return ask }
        if VoiceTurn.isStop(rest) { return .stop }
        if let moves = spoken ? CommandParser.spokenDirections(rest) : CommandParser.directions(rest) {
            return .direct(moves)
        }
        if isDraft(rest) || CommandParser.explicitQuestion(rest) { return .plan }
        // An ordinal is a reply to the displayed list, never a global control ID.
        let reply = CommandParser.canonical(removing(suffix, from: removing(prefix, from: rest)))
        if let position = choice(reply) { return .choose(position) }
        var activeBundle = bundle
        var result: [Action] = []
        var context = previous
        while !rest.isEmpty {
            let input = removing(prefix, from: rest)
            // Do this before removing punctuation, splitting clauses or
            // looking for negative words. The entire payload is literal.
            if let range = match(typing, in: input) {
                let text = String(input[range.upperBound...])
                guard !text.isEmpty else { return ask }
                result.append(.type(text))
                break
            }
            if let query = searchText(input) {
                guard !query.isEmpty else { return ask }
                result += [.navigate(.find), .type(query)]
                break
            }
            let boundary = match(separator, in: input)
            let clause = boundary.map { String(input[..<$0.lowerBound]) } ?? input
            let literalAddress = !spoken && (clause.contains("://") || clause.contains("/"))
            let cleaned = literalAddress ? clause : removing(suffix, from: clause)
            let words = CommandParser.canonical(cleaned)
            guard !words.isEmpty, match(ambiguous, in: words) == nil else { return ask }
            if unnamed.match(words) != nil { return .clarify("Which control? Include its visible name.") }

            let actions: [Action]
            if let reverse = reference(words) {
                guard let context else { return .clarify("What should I repeat or reverse?") }
                let action = context.action(reverse: reverse)
                if result.isEmpty {
                    guard boundary == nil else { return ask }
                    return .followUp(action)
                }
                actions = [action]
            } else if let navigation = PhraseBook.actions(words, bundle: activeBundle) {
                actions = navigation
            } else if let moves = spoken ? CommandParser.spokenDirections(cleaned) : CommandParser.directions(cleaned) {
                actions = moves
            } else if let range = match(launch, in: cleaned) {
                let destination = String(cleaned[range.upperBound...])
                if let url = repository(destination) {
                    actions = [.visit(url)]
                } else if let action = CommandParser.parse("open " + destination) {
                    actions = [action]
                } else { return ask }
            } else if let action = CommandParser.parse(cleaned) {
                actions = [action]
            } else {
                if boundary != nil || !result.isEmpty { return ask }
                return .plan
            }
            for action in actions {
                switch action {
                case .open(let name):
                    guard result.isEmpty else { return ask }
                    switch name.lowercased() {
                    case "calendar", "календарь": activeBundle = "com.apple.iCal"
                    case "spotify", "спотифай": activeBundle = "com.spotify.client"
                    default: activeBundle = nil
                    }
                case .visit: guard result.isEmpty else { return ask }
                default: break
                }
                result.append(action)
                context = FollowUp(action)
            }
            guard result.count <= 12 else { return ask }
            guard let boundary else { break }
            rest = String(input[boundary.upperBound...])
        }
        guard (1...12).contains(result.count) else { return ask }
        // Opening a URL establishes a browser process, but gives no proof
        // that the new tab has committed or that an editable field is safe.
        if case .visit = result.first, result.count > 1 {
            return .clarify("Open the site first. Check the loaded tab before the next command.")
        }
        return .direct(result)
    }

    /// Searches stop at insertion. Never interpret part of a search term
    /// as a click or as permission to submit a form.
    private static func searchText(_ input: String) -> String? {
        let term: String
        if let range = match(pageQuery, in: input) {
            term = String(input[range.upperBound...])
        } else if let result = pageSuffix.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
                  let range = Range(result.range(at: 1), in: input) {
            term = String(input[range])
        } else { return nil }
        if (term.hasPrefix("«") && term.hasSuffix("»")) ||
            (term.hasPrefix("“") && term.hasSuffix("”")) ||
            (term.hasPrefix("\"") && term.hasSuffix("\"")) {
            return String(term.dropFirst().dropLast())
        }
        return term
    }

    private static func choice(_ words: String) -> Int? {
        if let value = numbered.capture(words) { return Int(value) }
        guard let word = ordinal.capture(words) else { return nil }
        switch word {
        case "first", "первый", "первую", "первое", "первая": return 1
        case "second", "второй", "вторую", "второе", "вторая": return 2
        case "third", "третий", "третью", "третье", "третья": return 3
        case "fourth", "четвёртый", "четвёртую", "четвёртое", "четвёртая",
             "четвертый", "четвертую", "четвертое", "четвертая": return 4
        case "fifth", "пятый", "пятую", "пятое", "пятая": return 5
        case "sixth", "шестой", "шестую", "шестое", "шестая": return 6
        default: return nil
        }
    }

    private static func reference(_ words: String) -> Bool? {
        switch words {
        case "again", "one more time", "once more", "ещё раз", "еще раз", "повтори", "ещё", "еще": false
        case "back", "go the other way", "the other way", "обратно", "вернись обратно", "в обратную сторону": true
        default: nil
        }
    }

    private static let version = WholePhrase(#"(?:release|релиз) (v[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}) (?:for |для )?divesky"#)
    private static let releases = WholePhrase(#"(?:the )?(latest release|releases|последний релиз|релизы)(?: for| of| в| для)? (?:github )?([a-z0-9][a-z0-9-]{0,38}/[a-z0-9_-][a-z0-9._-]{0,99}|divesky)(?: on github| на github)?"#)

    private static func repository(_ destination: String) -> URL? {
        let phrase = CommandParser.canonical(destination)
        if let tag = version.capture(phrase) {
            return URL(string: "https://github.com/pvasylets/DiveSky/releases/tag/\(tag)")
        }
        guard let kind = releases.capture(phrase), let repo = releases.capture(phrase, index: 2) else { return nil }
        let name = repo == "divesky" ? "pvasylets/DiveSky" : repo
        let latest = kind == "latest release" || kind == "последний релиз"
        return URL(string: "https://github.com/\(name)/releases" + (latest ? "/latest" : ""))
    }

    private static func expression(_ pattern: String) -> NSRegularExpression {
        // All patterns are source constants.
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    private static func match(_ regex: NSRegularExpression, in input: String) -> Range<String.Index>? {
        regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input))
            .flatMap { Range($0.range, in: input) }
    }

    private static func removing(_ regex: NSRegularExpression, from input: String) -> String {
        guard let range = match(regex, in: input) else { return input }
        return input.replacingCharacters(in: range, with: "")
    }
}
