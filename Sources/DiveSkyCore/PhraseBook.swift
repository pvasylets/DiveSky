import Foundation

/// Anchored patterns keep filler words separate from the requested action.
/// Nothing on screen is parsed as a user command.
enum PhraseBook {
    private static let readScreen = WholePhrase(#"(?:прочти|прочитай),? что (?:на экране|в окне)"#)
    private static let englishEdge = WholePhrase(#"(?:(?:scroll|go|jump|take me|show me|back|return)(?: back)? (?:to )?)?(?:the )?(?:very )?(top|bottom)(?: of (?:the |this )?(?:page|feed|list))?"#)
    private static let russianEdge = WholePhrase(#"(?:(?:вернись|верни меня|прокрути|пролистай|перейди|давай) )?(?:(?:в|к|на|до) )?(?:(?:самый|самого|самое) )?(?:наверх|начало|началу|начала|верх|верха|низ|низа|конец|конца)(?: страницы| ленты| списка)?"#)
    private static let englishPage = WholePhrase(#"(?:scroll|page|move the page|go a page|scroll the (?:page|feed|list)) (?:a (?:little|bit) )?(up|down)(?: a (?:bit|little|page)| one page)?"#)
    private static let russianPage = WholePhrase(#"(?:прокрути|прокрутить|пролистай|пролистать|листани|листай|пролистаем|поднимись|опустись|покажи|покажи мне|давай|проскролль|скролль)(?: страницу| ленту| список)?(?: чуть| немного| на страницу| ещё| еще)? (вниз|вверх|ниже|выше)(?: по странице| в ленте)?"#)
    private static let calendarPeriod = WholePhrase(#"(?:(?:show|view|show me|go to|take me to|back to|покажи|покажи мне|посмотреть|вернись к|перейди на|открой) )?(?:the )?(today|tomorrow|yesterday|сегодня|сегодняшний день|сегодняшнему дню|завтра|вчера|(?:next|last|this) (?:week|month)|(?:следующую|прошлую|эту) неделю|(?:следующий|прошлый|этот) месяц|week view|month view|day view)(?: in (?:my )?calendar| в календаре)?"#)

    static func actions(_ words: String, bundle: String?) -> [Action]? {
        if readScreen.match(words) != nil { return [.readWindow] }
        if let action = common[words] { return [action] }
        if let action = scroll(words) { return [action] }
        if let steps = calendar(words) {
            return scoped(steps, app: "Calendar", bundle: bundle)
        }
        switch words {
        case "open search in spotify", "bring up search in spotify", "open spotify search",
             "открой поиск в spotify", "открой поиск в спотифай", "покажи поиск в spotify":
            return scoped([.musicSearch], app: "Spotify", bundle: bundle)
        case "spotify home", "go to spotify home", "на главную spotify":
            return scoped([.musicHome], app: "Spotify", bundle: bundle)
        case "search", "open search", "открой поиск", "поиск", "покажи поиск", "bring up search":
            return [.navigate(bundle == "com.spotify.client" ? .musicSearch : .find)]
        default: return nil
        }
    }

    private static func scoped(_ steps: [Navigation], app: String, bundle: String?) -> [Action] {
        let open: [Action] = steps.first?.requiredBundle == bundle ? [] : [.open(app)]
        return open + steps.map(Action.navigate)
    }

    private static let common: [String: Action] = [
        "show me the controls": .inspect, "show the controls": .inspect, "show controls": .inspect,
        "покажи элементы": .inspect, "покажи кнопки": .inspect, "покажи мне элементы": .inspect,
        "read the window": .readWindow, "read the screen": .readWindow, "read this window": .readWindow,
        "прочитай экран": .readWindow, "прочти окно": .readWindow, "прочитай текст на экране": .readWindow,
        "find on page": .navigate(.find), "find in page": .navigate(.find), "поиск по странице": .navigate(.find),
        "открой поиск на странице": .navigate(.find), "go forward": .navigate(.forward),
        "вперёд": .navigate(.forward), "вперед": .navigate(.forward), "вернись назад": .key(.goBack),
        "previous page": .key(.goBack), "go back a page": .key(.goBack), "go back": .key(.goBack),
        "next tab": .navigate(.nextTab), "switch to the next tab": .navigate(.nextTab),
        "следующая вкладка": .navigate(.nextTab), "переключись на следующую вкладку": .navigate(.nextTab),
        "предыдущая вкладка": .navigate(.previousTab), "previous tab": .navigate(.previousTab),
        "закрой поиск": .key(.escape), "dismiss search": .key(.escape), "close search": .key(.escape),
        "создай новый документ": .key(.newDocument), "create a new document": .key(.newDocument),
    ]

    private static func scroll(_ phrase: String) -> Action? {
        if englishEdge.match(phrase) != nil {
            return .navigate(phrase.contains("top") ? .top : .bottom)
        }
        if russianEdge.match(phrase) != nil {
            return .navigate(phrase.contains("низ") || phrase.contains("кон") ? .bottom : .top)
        }
        if let hit = englishPage.capture(phrase) {
            return .scroll(hit == "up" ? .up : .down)
        }
        if let hit = russianPage.capture(phrase) {
            return .scroll(hit == "вниз" || hit == "ниже" ? .down : .up)
        }
        switch phrase {
        case "show me more", "show more posts", "show me more posts", "keep scrolling", "a bit lower",
             "ниже", "чуть ниже", "покажи ещё", "покажи еще", "покажи ещё пару постов", "покажи ещё посты",
             "покажи что дальше в ленте", "покажи, что дальше в ленте", "дай посмотреть, что ниже в ленте":
            return .scroll(.down)
        case "выше", "чуть выше", "a bit higher", "scroll back up": return .scroll(.up)
        default: return nil
        }
    }

    private static func calendar(_ words: String) -> [Navigation]? {
        guard let hit = calendarPeriod.capture(words) else { return nil }
        switch hit {
        case "today", "сегодня", "сегодняшний день", "сегодняшнему дню": return [.today]
        case "tomorrow", "завтра": return [.day, .today, .nextPeriod]
        case "yesterday", "вчера": return [.day, .today, .previousPeriod]
        case "week view": return [.week]
        case "month view": return [.month]
        case "day view": return [.day]
        default:
            let view: Navigation = hit.contains("week") || hit.contains("неделю") ? .week : .month
            if hit.hasPrefix("next") || hit.hasPrefix("следующ") { return [view, .today, .nextPeriod] }
            if hit.hasPrefix("last") || hit.hasPrefix("прошл") { return [view, .today, .previousPeriod] }
            return [view, .today]
        }
    }
}
