import Foundation

/// Anchored patterns keep filler words separate from the requested action.
/// Nothing on screen is parsed as a user command.
enum PhraseBook {
    private static let readScreen = WholePhrase(#"(?:прочти|прочитай),? что (?:на экране|в окне)"#)
    static func actions(_ words: String, bundle: String?) -> [Action]? {
        if readScreen.match(words) != nil { return [.readWindow] }
        if let action = LanguageCatalog.current?.common[words] { return [action] }
        if let steps = CalendarLanguage.steps(words) {
            return scoped(steps, app: "Calendar", bundle: bundle)
        }
        switch LanguageCatalog.current?.scoped[words] {
        case .musicSearch:
            return scoped([.musicSearch], app: "Spotify", bundle: bundle)
        case .musicHome:
            return scoped([.musicHome], app: "Spotify", bundle: bundle)
        case .search:
            return [.navigate(bundle == "com.spotify.client" ? .musicSearch : .find)]
        case nil: return nil
        }
    }

    private static func scoped(_ steps: [Navigation], app: String, bundle: String?) -> [Action] {
        let open: [Action] = steps.first?.requiredBundle == bundle ? [] : [.open(app)]
        return open + steps.map(Action.navigate)
    }
}
