import Foundation

/// Ordinary navigation URLs only. No account IDs, tokens, draft bodies or
/// search queries. Never resolve a host from a page title or content.
public enum SiteNavigation {
    public static let browsers: Set<String> = ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox",
                                     "com.operasoftware.OperaAir", "com.microsoft.edgemac", "com.brave.Browser",
                                     "company.thebrowser.Browser", "com.operasoftware.Opera"]

    public static func isBrowserLaunch(_ action: Action) -> Bool {
        guard case .open(let name) = action else { return false }
        return ["browser", "web browser", "default browser", "default web browser",
                "safari", "google chrome", "chrome", "opera air"].contains(name.lowercased())
    }

    private static let named = WholePhrase(#"(x|twitter|linkedin|instagram|reddit|youtube|github|google docs|play 2048)(?: website| site| in (?:the |my )?browser)"#)
    private static let feed = WholePhrase(#"(x|twitter|linkedin|instagram|reddit)(?:['’]s)? (?:home feed|feed|timeline)"#)

    private static let community = WholePhrase(#"(?:r/)?([a-z0-9_]{3,21}) (?:community|subreddit) on reddit"#)

    static func namedSite(_ words: String) -> Action? {
        if let name = community.capture(words), let url = URL(string: "https://www.reddit.com/r/\(name)/") {
            return .visit(url)
        }
        guard let site = named.capture(words) ?? feed.capture(words),
              case .visit(let url) = CommandParser.parse("open " + site) else { return nil }
        return .visit(url)
    }

    /// A named site must open and be verified before an editor or search
    /// field is requested. Keep the unmodified query out of URLs.
    static func scoped(_ input: String) -> [Action]? {
        let lower = input.lowercased()
        for name in ["x", "twitter", "instagram", "linkedin", "reddit", "youtube", "github"] {
            let prefix = "search " + name + " for "
            if lower.hasPrefix(prefix), input.count > prefix.count,
               case .visit(let home) = CommandParser.parse("open " + name) {
                return [.visit(home), .surface(.search), .type(String(input.dropFirst(prefix.count)))]
            }
            let endings = [" on " + name, " in " + name]
            guard let suffix = endings.first(where: lower.hasSuffix), case .visit(let home) = CommandParser.parse("open " + name) else { continue }
            let request = String(input.dropLast(suffix.count))
            if ["x", "twitter", "instagram", "linkedin", "reddit"].contains(name),
               SurfaceLanguage.parse(CommandLanguage.normalize(CommandParser.canonical(request))) == .surface(.compose) {
                return [.visit(home), .surface(.compose)]
            }
            let verbs = name == "youtube" ? ["search for ", "look up ", "find videos about ", "find videos on "] : ["search for ", "look up "]
            if let verb = verbs.first(where: request.lowercased().hasPrefix) {
                let query = String(request.dropFirst(verb.count))
                if !query.isEmpty { return [.visit(home), .surface(.search), .type(query)] }
            }
        }
        return nil
    }

    public static func verifiedContinuation(_ actions: [Action]) -> Bool {
        guard actions.count >= 2, case .visit(let url) = actions[0],
              url.scheme == "https", url.user == nil, url.password == nil, url.port == nil,
              url.fragment == nil, url.query == nil else { return false }
        let rest = actions.dropFirst()
        if rest.first == .surface(.search) {
            if rest.count == 1 { return true }
            if rest.count == 2, case .type = rest.last { return true }
            return false
        }
        let social = ["x.com", "www.linkedin.com", "www.instagram.com", "www.reddit.com"]
        if rest.last == .surface(.compose) && !social.contains(url.host ?? "") { return false }
        return rest.enumerated().allSatisfy { index, action in
            switch action {
            case .scroll, .scrollBy, .navigate(.top), .navigate(.bottom): return true
            case .surface(.compose): return index == rest.count - 1
            default: return false
            }
        }
    }

    public static func arrived(at address: URL, for destination: URL) -> Bool {
        guard address.scheme == "https", address.host == destination.host,
              address.user == nil, address.password == nil, address.port == nil else { return false }
        if destination.host == "www.linkedin.com", destination.query == "shareActive=true" {
            return address.path == "/sharing/compose" ||
                (address.path == destination.path && address.query == destination.query)
        }
        let requestedPath = destination.path.isEmpty ? "/" : destination.path
        let observedPath = address.path.isEmpty ? "/" : address.path
        if destination.host == "x.com", requestedPath == "/", destination.query == nil,
           observedPath == "/home", address.query == nil { return true }
        return observedPath == requestedPath && address.query == destination.query
    }

    public static func destination(for intent: SurfaceIntent, at address: URL) -> URL? {
        guard address.scheme == "https", address.user == nil, address.password == nil, address.port == nil,
              let host = address.host?.lowercased() else { return nil }
        switch (host, intent) {
        case ("x.com", .compose), ("www.x.com", .compose): return URL(string: "https://x.com/compose/post")
        case ("linkedin.com", .compose), ("www.linkedin.com", .compose):
            return URL(string: "https://www.linkedin.com/feed/?shareActive=true")
        case ("www.reddit.com", .compose), ("reddit.com", .compose):
            return URL(string: "https://www.reddit.com/submit")
        case ("x.com", .home): return URL(string: "https://x.com/home")
        case ("www.linkedin.com", .home): return URL(string: "https://www.linkedin.com/feed/")
        case ("www.instagram.com", .home): return URL(string: "https://www.instagram.com/")
        case ("github.com", _):
            let parts = address.path.split(separator: "/")
            guard parts.count >= 2, parts.prefix(2).allSatisfy({ part in
                part.count <= 100 && part != "." && part != ".." && part.allSatisfy { c in
                    c.isASCII && (c.isLetter || c.isNumber || "-_.".contains(c))
                }
            }), !["settings", "orgs", "users", "marketplace", "search", "topics", "features", "login",
                   "notifications", "new", "account", "security", "dashboard", "sponsors"].contains(parts[0].lowercased())
            else { return nil }
            let suffix: String
            switch intent {
            case .readme: suffix = "#readme"
            case .issues: suffix = "/issues"
            case .pullRequests: suffix = "/pulls"
            case .releases: suffix = "/releases"
            case .files: suffix = ""
            default: return nil
            }
            return URL(string: "https://github.com/\(parts[0])/\(parts[1])\(suffix)")
        default: return nil
        }
    }
}
