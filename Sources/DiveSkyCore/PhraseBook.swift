import Foundation

/// Anchored patterns keep filler words separate from the requested action.
/// Nothing on screen is parsed as a user command.
enum PhraseBook {
    private static let readScreen = WholePhrase(#"(?:прочти|прочитай),? что (?:на экране|в окне)"#)
    static func actions(_ words: String, bundle: String?) -> [Action]? {
        if readScreen.match(words) != nil { return [.readWindow] }
        if let action = common[words] { return [action] }
        if let steps = CalendarLanguage.steps(words) {
            return scoped(steps, app: "Calendar", bundle: bundle)
        }
        switch words {
        case "open spotify's search", "open up spotify's search", "open up spotify search", "open search in spotify", "bring up search in spotify", "open spotify search",
             "открой поиск в spotify", "открой поиск в спотифай", "покажи поиск в spotify",
             "перейди в поиск в спотифае", "открой поиск в спотифае", "take me to search in spotify",
             "otworz wyszukiwanie w spotify", "wyszukaj w spotify", "open search on spotify":
            return scoped([.musicSearch], app: "Spotify", bundle: bundle)
        case "spotify home", "go to spotify home", "на главную spotify", "главная спотифай", "strona glowna spotify":
            return scoped([.musicHome], app: "Spotify", bundle: bundle)
        case "search", "open search", "открой поиск", "поиск", "покажи поиск", "bring up search", "wyszukiwanie", "otworz wyszukiwanie":
            return [.navigate(bundle == "com.spotify.client" ? .musicSearch : .find)]
        default: return nil
        }
    }

    private static func scoped(_ steps: [Navigation], app: String, bundle: String?) -> [Action] {
        let open: [Action] = steps.first?.requiredBundle == bundle ? [] : [.open(app)]
        return open + steps.map(Action.navigate)
    }

    private static let common: [String: Action] = [
        "which buttons can i click": .inspect, "what controls are available": .inspect,
        "какие тут есть кнопки": .inspect, "какие кнопки доступны": .inspect,
        "pokaz przyciski": .inspect, "pokaz elementy": .inspect, "przeczytaj okno": .readWindow,
        "znajdz na stronie": .navigate(.find), "zamknij wyszukiwanie": .key(.escape),
        "nastepna karta": .navigate(.nextTab), "poprzednia karta": .navigate(.previousTab),
        "wstecz": .key(.goBack), "wroc": .key(.goBack), "dalej": .navigate(.forward),
        "zamknij karte": .key(.closeTab), "nowy dokument": .key(.newDocument),
        "utworz nowy dokument": .key(.newDocument), "otworz nowy dokument": .key(.newDocument),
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
}
