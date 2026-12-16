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
        switch self {
        case .compose: ["start a post", "create post", "create a post", "new post", "compose post", "create a new post"]
        case .dictate: []
        case .search: ["search", "search query", "search input", "search field", "search here", "search this site", "search or jump to",
                       "search reddit", "search youtube", "search maps", "what do you want to play",
                       "поиск", "пошук", "szukaj", "поиск на карте", "пошук на карті", "пошук на карті та адрес"]
        case .home: ["home", "home feed", "feed", "news feed"]
        case .profile: ["my profile", "profile", "view profile", "your profile"]
        case .settings: ["settings", "settings and privacy", "settings & privacy"]
        case .explore: ["explore", "discover"]
        case .notifications: ["notifications", "activity"]
        case .saved: ["saved", "bookmarks", "saved items"]
        case .library: ["your library", "library", "my library"]
        case .history: ["history", "watch history"]
        case .subscriptions: ["subscriptions"]
        case .trending: ["trending", "trending now"]
        case .following: ["following"]
        case .forYou: ["for you", "recommended"]
        case .issues: ["issues"]
        case .pullRequests: ["pull requests"]
        case .readme: ["readme", "readme.md"]
        case .files: ["code"]
        case .releases: ["releases"]
        case .play: ["play", "play (k)", "resume playback"]
        case .pause: ["pause", "pause (k)", "pause playback"]
        case .nextTrack: ["next track", "skip to next"]
        case .previousTrack: ["previous track", "skip to previous"]
        case .mute: ["mute", "mute (m)"]
        case .unmute: ["unmute", "unmute (m)"]
        case .captions: ["subtitles/closed captions (c)", "captions", "subtitles"]
        case .zoomIn: ["zoom in"]
        case .zoomOut: ["zoom out"]
        case .directions: ["directions", "get directions"]
        }
    }

    /// Only known non-submitting destinations can run without review.
    /// This decision is separate from recognizing a likely control.
    public func permitsDirect(_ item: Control, host: String?, url: URL?) -> Bool {
        guard matches(item, host: host, url: url) else { return false }
        if self == .search { return true }
        guard self == .compose, item.role == "AXLink",
              let url, url.scheme == "https", url.host == host,
              url.port == nil, url.user == nil, url.password == nil, url.query == nil,
              url.fragment == nil else { return false }
        switch host {
        case "x.com", "www.x.com": return url.path == "/compose/post"
        case "www.instagram.com": return (url.path.isEmpty || url.path == "/") && item.name.lowercased() == "create"
        default: return false
        }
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
        let label = CommandParser.canonical(item.name).trimmingCharacters(in: CharacterSet(charactersIn: "… ."))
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
    private static let compose = WholePhrase(#"(?:(?:start|begin)(?: (?:writing|drafting|creating|composing|working on))?|open(?: up)?|create|make|compose|write|draft|bring up|pull up|prepare) (?:(?:a|the|my|another) )?(?:(?:new|fresh|blank|social) )?(?:post|tweet|thread|update|post editor|post composer|composer|status update)"#)
    private static let destination = WholePhrase(#"(?:(?:open(?: up)?|go to|switch to|show(?: me)?|take me to|jump to|bring up|pull up|check|view|look at|head to|see|visit|browse|display) )?(?:(?:the|my|our|this|your) )?(.+)"#)
    private static let playback = WholePhrase(#"(play|resume|pause|mute|unmute)(?: (?:the |this |my )?(?:song|music|track|video|podcast|audio|playback))?"#)
    private static let search = WholePhrase(#"(?:open|use|focus|click|tap|go to|put the cursor in)(?: on)? (?:the |this |my )?(?:site |app )?search (?:box|bar|field)"#)
    private static let feed = WholePhrase(#"(?:(?:show me|see|check|look at) (?:what's|what is) (?:new|happening|going on) (?:in|on) (?:my|the) (?:feed|timeline)|(?:scroll|browse|skim)(?: through)? (?:the|my|this) (?:feed|timeline|posts|home feed))"#)

    static func parse(_ words: String) -> Action? {
        if compose.match(words) != nil { return .surface(.compose) }
        if search.match(words) != nil { return .surface(.search) }
        if feed.match(words) != nil { return .scroll(.down) }
        switch words {
        case "show the compose box", "show me the compose box", "open the compose box", "start drafting something", "share something", "share an update", "post something", "post an update", "get ready to post",
             "start sharing something", "write something here", "start a new thread": return .surface(.compose)
        case "start dictation", "begin dictation", "start dictating", "dictation mode",
             "let me dictate", "start taking dictation", "take dictation", "switch to dictation": return .surface(.dictate)
        case "open site search", "search this site", "focus the search box", "focus search",
             "open the search bar", "use the search bar", "go to the search field": return .surface(.search)
        case "skip this song", "skip this track", "skip to the next track", "next song", "next track", "play the next song": return .surface(.nextTrack)
        case "previous song", "previous track", "play the previous song", "go back one track": return .surface(.previousTrack)
        case "toggle captions", "toggle subtitles": return .surface(.captions)
        case "zoom in on the map", "zoom the map in": return .surface(.zoomIn)
        case "zoom out on the map", "zoom the map out": return .surface(.zoomOut)
        case "back a bit", "go back a bit", "back up a little", "back up a bit", "a little higher": return .scrollBy(.up, .small)
        case "a little lower", "a bit farther down": return .scrollBy(.down, .small)
        default: break
        }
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
        let intent: SurfaceIntent
        switch name {
        case "home feed", "news feed", "feed", "timeline", "home page": intent = .home
        case "profile", "profile page", "account profile": intent = .profile
        case "site settings", "account settings", "privacy settings": intent = .settings
        case "explore", "explore page", "discover page": intent = .explore
        case "notifications", "notification center": intent = .notifications
        case "saved posts", "saved items", "bookmarks": intent = .saved
        case "music library", "video library", "library": intent = .library
        case "watch history", "listening history": intent = .history
        case "subscriptions": intent = .subscriptions
        case "trending page", "trending videos", "trending": intent = .trending
        case "following feed": intent = .following
        case "for you feed", "for you tab", "recommended feed": intent = .forYou
        case "issues", "issues tab", "repository issues", "open issues": intent = .issues
        case "pull requests", "pull requests tab": intent = .pullRequests
        case "readme", "readme file", "repository readme", "readme.md": intent = .readme
        case "code tab", "repository files": intent = .files
        case "releases tab", "repository releases": intent = .releases
        case "directions", "driving directions": intent = .directions
        default: return nil
        }
        return .surface(intent)
    }
}
