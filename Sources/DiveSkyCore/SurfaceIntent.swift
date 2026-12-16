import Foundation

/// A capability is resolved against enabled controls in the current window.
/// These are never submitted to a model for a best-effort click.
public enum SurfaceIntent: String, Sendable, CaseIterable {
    case compose = "Start a post"
    case dictate = "Start dictation"
    case search = "Focus site search"
    case home = "Open home feed"
    case profile = "Show profile"
    case settings = "Show site settings"
    case explore = "Explore"
    case notifications = "Show notifications"
    case saved = "Show saved items"
    case library = "Show library"
    case history = "Show history"
    case subscriptions = "Show subscriptions"
    case trending = "Show trending"
    case following = "Show following feed"
    case forYou = "Show recommended feed"
    case issues = "Show issues"
    case pullRequests = "Show pull requests"
    case readme = "Show README"
    case files = "Show code"
    case releases = "Show releases"
    case play = "Play media"
    case pause = "Pause media"
    case nextTrack = "Next track"
    case previousTrack = "Previous track"
    case mute = "Mute media"
    case unmute = "Unmute media"
    case captions = "Toggle captions"
    case zoomIn = "Zoom map in"
    case zoomOut = "Zoom map out"
    case directions = "Show directions"

    public var labels: [String] {
        LanguageCatalog.current?.labels[self] ?? []
    }

    /// Only focus can be direct. Even an ordinary link may intercept a click.
    public func permitsDirect(_ item: Control, host: String?, url: URL?) -> Bool {
        self == .search && matches(item, host: host, url: url)
    }

    /// Some sites expose a disclosure before creating a search input.
    /// A generic Search button could submit a form, so never press one.
    public static func revealsSearch(_ item: Control, host: String?, url: URL?) -> Bool {
        guard item.enabled else { return false }
        let name = CommandParser.canonical(item.name).trimmingCharacters(in: CharacterSet(charactersIn: "… ."))
        if host == "www.instagram.com" && item.role == "AXLink" {
            return name == "search" && url?.absoluteString == "https://www.instagram.com/explore/"
        }
        guard item.role == "AXButton" else { return false }
        if host == "github.com" && ["search or jump to", "open quick search dialog, type / to search", "type / to search"].contains(name) { return true }
        return false
    }

    public func matches(_ item: Control, host: String?, url: URL? = nil) -> Bool {
        guard item.enabled else { return false }
        let label = CommandParser.canonical(item.name).trimmingCharacters(in: CharacterSet(charactersIn: "… .?"))
        if self == .search {
            guard ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"].contains(item.role) else { return false }
            return item.role == "AXSearchField" || labels.contains(label)
        }
        guard ["AXButton", "AXLink", "AXTab", "AXRadioButton", "AXMenuItem"].contains(item.role) else { return false }
        if self == .compose {
            // “Post” is also a submit button. Only accept the exact X composer link.
            if label == "post" {
                return item.role == "AXLink" && ["x.com", "www.x.com"].contains(host)
                    && url?.scheme == "https" && url?.host == host && url?.path == "/compose/post"
            }
            if label == "create" {
                return ["instagram.com", "www.instagram.com"].contains(host)
            }
        }
        return labels.contains(label)
    }
}

enum SurfaceLanguage {
    private static let compose = WholePhrase(#"(?:(?:start|begin)(?: (?:writing|drafting|creating|composing|working on))?|open(?: up)?|create|make|put together|compose|write|draft|bring up|pull up|prepare) (?:(?:a|the|my|another) )?(?:(?:new|fresh|blank|social) )?(?:post|tweet|thread|update|post editor|post composer|composer|status update)"#)
    private static let destination = WholePhrase(#"(?:(?:open(?: up)?|go to|switch to|show(?: me)?|take me to|jump to|bring up|pull up|check|view|look at|head to|see|visit|browse|display) )?(?:(?:the|my|our|this|your) )?(.+)"#)
    private static let playback = WholePhrase(#"(play|resume|pause|mute|unmute)(?: (?:the |this |my )?(?:song|music|track|video|podcast|audio|playback))?"#)
    private static let search = WholePhrase(#"(?:open|use|focus|click|tap|go to|put (?:my|the) cursor in)(?: on)? (?:the |this |my )?(?:site |app )?search (?:box|bar|field)"#)
    private static let feed = WholePhrase(#"(?:(?:show me|see|check|look at) (?:what's|what is) (?:new|happening|going on) (?:in|on) (?:my|the) (?:feed|timeline)|(?:scroll|browse|skim)(?: through)? (?:the|my|this) (?:feed|timeline|posts|home feed))"#)

    static func parse(_ words: String) -> Action? {
        if compose.match(words) != nil { return .surface(.compose) }
        if search.match(words) != nil { return .surface(.search) }
        if feed.match(words) != nil { return .scroll(.down) }
        if let action = LanguageCatalog.current?.surfacePhrases[words] { return action }
        if let verb = playback.capture(words) {
            switch verb {
            case "play", "resume": return .surface(.play)
            case "pause": return .surface(.pause)
            case "mute": return .surface(.mute)
            case "unmute": return .surface(.unmute)
            default: break
            }
        }
        guard let name = destination.capture(words) else { return nil }
        return LanguageCatalog.current?.destinations[name].map(Action.surface)
    }
}
