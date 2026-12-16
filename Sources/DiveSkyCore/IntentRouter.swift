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
    private static let separator = expression(#",?\s+(?:(?:and )?then|(?:и )?(?:затем|потом)|а потом|а дальше|(?:a |i )?(?:potem|następnie|nastepnie)|(?:and|и|i)(?= (?:scroll |go |open |switch |click |type |press |show |нажми |прокрути |открой |введи |покажи |вернись |przewiń |otwórz |kliknij |wpisz )))\s+"#)
    private static let prefix = expression(#"^(?:(?:actually|um|uh|well|please|okay|ok|hey|all right|alright|now|just|kindly|could you help me|can you help me|would you kindly|would it be possible to|would you be able to|do me a favor and|i need to|i wanna|go ahead and|could we|would you please|could you(?: please)?|would you(?: mind)?|can you|can we|will you|let['’]s|i['’]d like you to|i would like you to|i would like to|i['’]d like to|i want to|i need you to|пожалуйста|давай|можешь(?: ли ты)?|можно|а теперь|теперь|хочу|не мог бы ты|давай-ка|будь добр|мне нужно|proszę|prosze|możesz|mozesz|czy możesz|czy mozesz|chcę|chce|a teraz|teraz),?\s+)+"#)
    private static let suffix = expression(#"(?:,?\s+(?:for me,? (?:please|thanks|thank you)|please,? for me|please|for me|right now|thanks|пожалуйста|proszę|prosze))?[.!?, ]+$|,?\s+(?:for me,? (?:please|thanks|thank you)|please,? for me|please|for me|right now|thanks|пожалуйста|proszę|prosze)$"#)
    private static let ambiguous = expression(#"(?:^|[\s,])(?:or|или|либо|не|нет|ни|don['’]t|dont|not|never|instead of|кроме|кроме как|nie|nigdy|albo|lub|czy|bez|except|unless|if|если|jesli|without|neither|nor|no|cannot|can't|shouldn't|but|но|ale)(?:[\s,]|$)"#)
    private static let launch = expression(#"^(?:open(?: up)?|firing up|launch|start(?: up)?|navigate to|visit|browse to|go over to|go back to|get me into|switch over to|jump to|bring up|bring back|take me over to|load|fire up|show(?: me)?|take me to|switch to|go to|открой(?:-ка)?|открыть|покажи(?:-ка)?|показать|запусти|запустить|перейди (?:в|на)|переключись на|переключись в|зайди (?:в|на)|посмотреть|otw[oó]rz|uruchom|poka[zż]|prze[j]?d[zź] (?:do|na)|wejd[zź] (?:do|na)|odpal|bring me to|pull up|head to|head over to)(?:\s+(?:my|the|мне|мой|mi))?(?:,? пожалуйста,?)?\s+"#)
    private static let blankDocument = WholePhrase(#"(?:open|launch|start) (notes|textedit|text edit),? (?:and then|then|and) (?:open|make|create|start) (?:a )?(?:new|blank) (note|document)"#)
    private static let foreground = expression(#"^(?:bring|move|send|switch) (?:my |the )?(.+?) to (?:the )?(?:front|foreground)$"#)
    private static let unnamed = WholePhrase(#"(?:click|tap|нажми|кликни|kliknij|press|activate|hit|choose|select|focus|push)(?: on| на| w)?(?: the)?(?: first| second| third| last| next| previous| правую| левую)? (?:link|button|field|text field|text box|option|кнопку|ссылку|поле|это|it|that|there|przycisk|pole|to)"#)
    private static let control = expression(#"^(?:press|activate|hit|choose|select|focus(?: on)?|push)\s+(?=(?:the )?(?:button|link|field|text field|text box|tab|option) )"#)
    private static let typing = expression(#"^(?:type(?: exactly| the words| the following(?: text| words)?)?|insert text|enter text|input text|dictate|напечатай|введи|вставь текст|набери|wpisz|wstaw tekst|wprowadź|wprowadz)[:：]?\s+"#)
    private static let siteQuery = expression(#"^(?:search (?:this site|this app|the site|here) for|look up|search for)\s+"#)
    private static let pageQuery = expression(#"^(?:(?:find|search|look) (?:on (?:this|the) page|in (?:this|the) (?:window|page|document)|(?:this|the) page(?= for ))(?: for)?|найди (?:на (?:этой )?странице|в (?:этом )?окне)|znajd[zź] (?:na (?:tej )?stronie|w (?:tym )?oknie))\s*[:：]?\s+"#)
    private static let pageSuffix = expression(#"^(?:find|look for|search for)\s+(?:the words? )?(.+)\s+(?:on (?:the|this|the current) page|in (?:this|the) (?:window|document))$"#)
    private static let ordinal = WholePhrase(#"(?:(?:choose|pick|выбери|выбираю|wybierz) )?(?:the )?([a-zа-яё]+)(?: one| option| вариант)?"#)
    private static let numbered = WholePhrase(#"(?:option|number|номер|вариант|numer|opcja) ([0-9]{1,3})"#)
    private static let ask = Route.clarify("Please specify one unambiguous action and its target.")

    static func replyWords(_ input: String) -> String {
        CommandLanguage.normalize(CommandParser.canonical(removing(suffix, from: removing(prefix, from: input))))
    }

    private static let correction = WholePhrase(#"(?:(?:sorry|oops|actually|no|wait),? )?(?:(?:i meant(?: to say)?|make that|i mean) (.+?)|use (.+?) instead)"#)
    private static let unresolvedTarget = WholePhrase(#"(?:(?:click|tap|press|choose|select|open|launch|show|go to|switch to|take me back to) (?:on )?(?:(?:the|that|this) )?(?:(?:whichever|whatever|either)(?: .+)?|(?:some |any |this |that |the )?one (?:of|i|we|you|that|at|near|above|below|under|by|beside|from|on|in|to) .+|(?:other|same|different) (?:one|thing|tab|window|app|button|link|result|match|option|item)(?: as before| from before| again)?|that one))"#)
    private static let startRunning = WholePhrase(#"(?i)(?:get|bring) (safari|chrome|google chrome|opera air|finder|notes|textedit|calendar|maps|mail|spotify) (?:up and running|open|up)"#)
    private static let vagueReference = WholePhrase(#"(?:(?:open(?: up)?|launch|start|show|go to|click|tap|press|select|choose|switch to) (?:on )?(?:that |this |the |either |another )?(?:other |same |previous |next )?one(?: on (?:the )?(?:left|right)| from before)?|(?:go|take me|switch) there(?: instead)?)"#)
    private static let clickChoice = WholePhrase(#"(?:click|tap|press)(?: on)? (?:the )?((?:first|second|third|fourth|fifth|sixth) (?:one|match|option|result|item))"#)
    private static let relativeChoice = WholePhrase(#"(?:(?:go with|take|pick|choose|select|i was thinking of|i meant|make it) )?(?:the )?(?:(?:option|result|item|choice) )?(?:number )?(one|two|three|four|five|six|first|second|third|fourth|fifth|sixth)(?: (?:item|one|option|choice|result|match|link))?"#)

    static func question(_ raw: String) -> Bool {
        let request = removing(prefix, from: raw.trimmingCharacters(in: .whitespacesAndNewlines))
        let phrase = CommandParser.canonical(request)
        return CommandParser.explicitQuestion(request) ||
            ["show me which ", "show me where ", "show me how ", "show me what "].contains(where: phrase.hasPrefix)
    }

    /// Composition requests supply a brief. They never authorize a click,
    /// key press or submission, even when the brief contains such verbs.
    public static func isDraft(_ text: String) -> Bool {
        let request = removing(prefix, from: text.trimmingCharacters(in: .whitespacesAndNewlines))
        let words = CommandParser.canonical(request)
        return ["draft ", "compose ", "write ", "напиши ", "составь ", "сочини ", "napisz ", "stwórz tekst ", "przygotuj "].contains(where: words.hasPrefix)
    }

    public static func route(_ raw: String, bundle: String? = nil, previous: FollowUp? = nil,
                             spoken: Bool = false) -> Route {
        var rest = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rest.isEmpty, rest.count <= CommandParser.maxInputLength else { return ask }
        if VoiceTurn.isStop(rest) { return .stop }
        guard LanguageCatalog.current != nil else { return .clarify("Command vocabulary unavailable. Check the installation.") }
        let corrected = CommandParser.canonical(rest).trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        if let reply = NavigationReply.contextual(replyWords(rest), previous: previous) { return reply }
        if let subject = correction.capture(corrected) ?? correction.capture(corrected, index: 2)
            ?? correction.capture(replyWords(rest)) ?? correction.capture(replyWords(rest), index: 2) {
            let name = subject.hasSuffix(" instead") ? String(subject.dropLast(8)) : subject
            if let position = choice(name) { return .choose(position) }
            guard ["instagram", "github", "x", "linkedin", "twitter", "youtube", "reddit", "spotify", "calendar",
                   "safari", "opera air", "google chrome", "finder", "maps", "notes", "textedit"].contains(name),
                  let action = CommandParser.parse("open " + name) else { return ask }
            return .direct([action])
        }
        if let moves = spoken ? CommandParser.spokenDirections(rest) : CommandParser.directions(rest) {
            return .direct(moves)
        }
        let utterance = replyWords(rest)
        let scoped = removing(suffix, from: removing(prefix, from: rest))
        if let name = startRunning.capture(scoped) { return .direct([.open(name)]) }
        if let app = blankDocument.capture(utterance), let kind = blankDocument.capture(utterance, index: 2),
           (app == "notes") == (kind == "note") {
            return .direct([.open(app == "notes" ? "Notes" : "TextEdit"), .key(.newDocument)])
        }
        if match(pageQuery, in: scoped) == nil, FieldLanguage.ambiguousSearch(scoped) { return ask }
        if let route = FieldLanguage.search(scoped) ?? SiteNavigation.scoped(scoped) {
            return .direct(route)
        }
        if SurfaceLanguage.parse(utterance) == .surface(.compose) { return .direct([.surface(.compose)]) }
        if isDraft(rest) { return .plan }
        // An ordinal is a reply to the displayed list, never a global control ID.
        let reply = CommandParser.canonical(removing(suffix, from: removing(prefix, from: rest)))
        if CommandParser.explicitQuestion(rest) || CommandParser.explicitQuestion(reply) {
            if let safe = EnglishPatterns.match(CommandLanguage.normalize(reply)), safe == .inspect || safe == .scroll(.down) || safe == .shortcut(.newTab) {
                return .direct([safe])
            }
            if let safe = PhraseBook.actions(CommandLanguage.normalize(reply), bundle: bundle),
               safe == [.inspect] || safe == [.readWindow] { return .direct(safe) }
            return .plan
        }
        if let ordinal = clickChoice.capture(utterance), let position = choice(ordinal) { return .choose(position) }
        if vagueReference.match(utterance) != nil { return ask }
        if let position = choice(CommandLanguage.normalize(reply)) { return .choose(position) }
        var activeBundle = bundle
        var result: [Action] = []
        var context = previous
        while !rest.isEmpty {
            let input = removing(prefix, from: rest)
            // Do this before removing punctuation, splitting clauses or
            // looking for negative words. The entire payload is literal.
            if input.lowercased().hasPrefix("type or ") { return ask }
            if let fields = FieldLanguage.actions(input) {
                guard result.isEmpty else { return ask }
                return .direct(fields)
            }
            if let range = match(typing, in: input) {
                let text = String(input[range.upperBound...])
                guard !text.isEmpty else { return ask }
                result.append(.type(text))
                break
            }
            // Bare "enter ..." can describe typing, visiting a destination
            // or changing modes. Do not infer a key press or dictation.
            if input.lowercased().hasPrefix("enter ") || input.lowercased().hasPrefix("input ") {
                return .clarify("To insert words, say “type” followed by the text. For the key, say “press Return”.")
            }
            if let query = searchText(input) {
                guard !query.isEmpty else { return ask }
                result += [.navigate(.find), .type(query)]
                break
            }
            if let range = match(siteQuery, in: input) {
                let term = String(input[range.upperBound...])
                guard !term.isEmpty, result.isEmpty else { return ask }
                return .direct([.surface(.search), .type(term)])
            }
            let quoted = input.firstIndex(where: { "\"“«".contains($0) })
            let boundary = match(separator, in: input).flatMap { range in
                quoted.map { range.lowerBound < $0 } == false ? nil : range
            }
            let clause = boundary.map { String(input[..<$0.lowerBound]) } ?? input
            let literalAddress = !spoken && (clause.contains("://") || clause.contains("/"))
            let original = literalAddress ? clause : removing(suffix, from: clause)
            let cleaned = repairDestination(NamedTarget.reorder(original), spoken: spoken)
            let words = CommandLanguage.normalize(CommandParser.canonical(cleaned))
            guard let syntax = commandSyntax(words), match(ambiguous, in: syntax) == nil else { return ask }
            if vagueReference.match(words) != nil || unresolvedTarget.match(words) != nil { return ask }
            if words == "click the tab" || words == "click on the tab" || unnamed.match(words) != nil { return .clarify("Which control? Include its visible name.") }

            let actions: [Action]
            if let reply = NavigationReply.parse(words) {
                if case .continueScroll = reply, context == nil {
                    actions = [.scroll(.down)]
                } else {
                    guard let action = reply.resolve(context) else {
                        return .clarify("What should I repeat or reverse?")
                    }
                    if result.isEmpty {
                        guard boundary == nil else { return ask }
                        return .followUp(action)
                    }
                    actions = [action]
                }
            } else if ["go back to the tab i was just using", "take me to the tab i was just on", "go back to my last tab"].contains(words) {
                guard case .tab = context else { return .clarify("Which tab should I return to?") }
                guard let step = context, boundary == nil, result.isEmpty else { return ask }
                return .followUp(step.action(reverse: true))
            } else if let surface = SurfaceLanguage.parse(words) {
                actions = [surface]
            } else if let fixed = EnglishPatterns.match(words) {
                actions = [fixed]
            } else if let shortcut = KeyboardLanguage.parse(words) {
                actions = [shortcut]
            } else if let navigation = PhraseBook.actions(words, bundle: activeBundle) {
                actions = navigation
            } else if let moves = spoken ? CommandParser.spokenDirections(cleaned) : CommandParser.directions(cleaned) {
                actions = moves
            } else if let navigation = NavigationClassifier.actions(words, spoken: spoken) {
                actions = navigation
            } else if KeyboardLanguage.looksLikeChord(words) || unresolved(syntax) {
                return ask
            } else if let name = foreground.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
                      let range = Range(name.range(at: 1), in: cleaned),
                      case .open(let app) = CommandParser.parse("open " + cleaned[range]) {
                actions = [.open(app)]
            } else if let range = match(launch, in: cleaned) {
                var destination = String(cleaned[range.upperBound...])
                if destination.lowercased().hasSuffix(" now") {
                    let name = String(destination.dropLast(4))
                    guard ["safari", "chrome", "opera air", "google chrome", "textedit", "text edit",
                           "notes", "finder", "calendar", "maps", "mail", "spotify", "x", "linkedin",
                           "github", "reddit", "youtube", "instagram"].contains(name.lowercased()) else { return ask }
                    destination = name
                }
                let spokenName = CommandLanguage.normalize(CommandParser.canonical(destination))
                if ["link", "button", "field", "that", "it", "app", "application"].contains(spokenName) { return ask }
                if spokenName.hasSuffix(" in this tab") || spokenName.hasSuffix(" in the current tab") {
                    return .clarify("I can open a website, but cannot guarantee the current tab.")
                }
                if let site = SiteNavigation.namedSite(spokenName) {
                    actions = [site]
                } else if let name = NamedTarget.appName(destination) {
                    actions = [.open(name)]
                } else if (words.hasPrefix("open ") || words.hasPrefix("go to ")) &&
                    (spokenName.hasPrefix("link ") || spokenName.hasPrefix("field ")) {
                    actions = [.press(destination)]
                } else if let url = repository(destination) {
                    actions = [.visit(url)]
                } else if let action = CommandParser.parse("open " + destination) {
                    if case .open = action, refersToContent(spokenName) {
                        return result.isEmpty && boundary == nil ? .plan : ask
                    }
                    actions = [action]
                } else { return ask }
            } else if let range = match(control, in: cleaned) {
                actions = [.press(String(cleaned[range.upperBound...]))]
            } else if let action = CommandParser.parse(cleaned) {
                actions = [action]
            } else if let selection = FieldLanguage.selection(words) {
                actions = [selection]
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
                case .visit(let url):
                    if !result.isEmpty {
                        guard result.count == 1, SiteNavigation.isBrowserLaunch(result[0]),
                              url.scheme == "https", url.user == nil, url.password == nil, url.port == nil
                        else { return ask }
                    }
                default: break
                }
                result.append(action)
                context = FollowUp(action)
            }
            guard result.count <= 12 else { return ask }
            guard let boundary else { break }
            rest = String(input[boundary.upperBound...])
            if actions.contains(where: changesTarget) {
                // A tab switch can only be followed by one viewport action,
                // never typing, pressing a key or invoking a control.
                guard let activeBundle, SiteNavigation.browsers.contains(activeBundle),
                      result.count == 1, [.navigate(.nextTab), .navigate(.previousTab)].contains(result[0]),
                      let next = viewport(replyWords(rest)) else { return ask }
                result.append(next)
                break
            }
        }
        guard (1...12).contains(result.count) else { return ask }
        // Opening a URL establishes a browser process, but gives no proof
        // that the new tab has committed or that an editable field is safe.
        let launchesBrowser = SiteNavigation.isBrowserLaunch(result[0])
        let webSteps = launchesBrowser ? Array(result.dropFirst()) : result
        if case .visit = webSteps.first, webSteps.count > 1 {
            guard launchesBrowser || bundle.map(SiteNavigation.browsers.contains) == true,
                  SiteNavigation.verifiedContinuation(webSteps) else {
                return .clarify("Select a browser or open the site before the next command.")
            }
        }
        let distance = result.reduce(0) { total, action in
            if case .scrollBy(_, .pixels(let amount)) = action { return total + amount }
            return total
        }
        guard distance <= 6000 else { return ask }
        return .direct(result)
    }

    /// Only a complete, known destination can be corrected before the
    /// ambiguity check. For instance, "Spot if I" contains the word "if".
    private static func repairDestination(_ input: String, spoken: Bool) -> String {
        guard spoken, let range = match(launch, in: input) else { return input }
        let name = String(input[range.upperBound...])
        let key = CommandLanguage.normalize(CommandParser.canonical(name))
        guard let corrected = SpeechVocabulary.destinations[key] else { return input }
        return input[range] + corrected
    }

    /// The only remaining quoted argument can be a final, literal control
    /// name. Keep its contents out of negation and conjunction checks.
    private static func commandSyntax(_ words: String) -> String? {
        guard !words.isEmpty else { return nil }
        guard let start = words.firstIndex(where: { "\"“«".contains($0) }) else { return words }
        let syntax = String(words[..<start])
        let label = words[start...]
        let closers: [Character: Character] = ["\"": "\"", "“": "”", "«": "»"]
        guard label.count > 2, label.last == closers[words[start]],
              !label.dropFirst().dropLast().contains(where: { "\"“«”»".contains($0) }),
              match(control, in: words) != nil ||
              ["click ", "tap ", "нажми ", "кликни ", "kliknij "].contains(where: syntax.hasPrefix)
        else { return nil }
        return syntax
    }

    private static func viewport(_ words: String) -> Action? {
        let choices = EnglishPatterns.match(words).map { [$0] }
            ?? PhraseBook.actions(words, bundle: nil)
            ?? NavigationClassifier.actions(words, spoken: false)
        guard let choices, choices.count == 1, let candidate = choices.first else { return nil }
        switch candidate {
        case .scroll, .scrollBy, .navigate(.top), .navigate(.bottom): return candidate
        default: return nil
        }
    }

    private static func changesTarget(_ action: Action) -> Bool {
        switch action {
        case .navigate(.nextTab), .navigate(.previousTab), .navigate(.forward),
             .key(.closeTab), .key(.goBack), .key(.enter), .press, .pressText, .surface,
             .shortcut(.newTab), .shortcut(.reopenTab), .shortcut(.reload),
             .shortcut(.minimize), .shortcut(.hide), .shortcut(.preferences): true
        default: false
        }
    }

    private static func unresolved(_ words: String) -> Bool {
        let tokens = words.split(whereSeparator: { $0 == " " || $0 == "," })
        if tokens.contains(where: { ["and", "then", "и", "затем", "потом", "potem"].contains($0) }) { return true }
        guard let first = tokens.first else { return true }
        return ["scroll", "scrolling", "scrawl", "skroll", "прокрути", "przewin", "zoom"].contains(first) ||
            ["pixels", "pixel", "px", "twice", "thrice", "times"].contains(tokens.last ?? "")
    }

    private static func refersToContent(_ name: String) -> Bool {
        let tokens = name.split(separator: " ")
        guard let first = tokens.first else { return true }
        return ["tab", "same", "a", "an", "post", "thread", "email", "emails", "message", "messages", "inbox", "last", "latest", "what", "what's", "which", "who", "where", "why", "how",
                "posts", "files", "events", "all", "recent", "next", "previous"].contains(first) ||
            tokens.contains(where: { ["from", "about", "containing", "yesterday", "below", "above", "website", "webpage", "homepage"].contains($0) })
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
        if words.contains(" "), let word = relativeChoice.capture(words) {
            if let index = ["one", "two", "three", "four", "five", "six"].firstIndex(of: word) { return index + 1 }
            if let index = ["first", "second", "third", "fourth", "fifth", "sixth"].firstIndex(of: word) { return index + 1 }
        }
        if let value = numbered.capture(words) { return Int(value) }
        guard let word = ordinal.capture(words) else { return nil }
        switch word {
        case "pierwszy", "pierwsza", "pierwsze", "first", "первый", "первую", "первое", "первая": return 1
        case "drugi", "druga", "drugie", "second", "второй", "вторую", "второе", "вторая": return 2
        case "trzeci", "trzecia", "trzecie", "third", "третий", "третью", "третье", "третья": return 3
        case "czwarty", "czwarta", "czwarte", "fourth", "четвёртый", "четвёртую", "четвёртое", "четвёртая",
             "четвертый", "четвертую", "четвертое", "четвертая": return 4
        case "piaty", "piata", "piate", "fifth", "пятый", "пятую", "пятое", "пятая": return 5
        case "szosty", "szosta", "szoste", "sixth", "шестой", "шестую", "шестое", "шестая": return 6
        default: return nil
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
