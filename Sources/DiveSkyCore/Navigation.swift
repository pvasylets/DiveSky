/// Semantic operations are independent of macOS key codes. Application-only
/// shortcuts must pass a bundle check immediately before dispatch.
public enum Navigation: String, Equatable, Sendable {
    case top = "Go to top"
    case bottom = "Go to bottom"
    case find = "Find in window"
    case nextTab = "Next tab"
    case previousTab = "Previous tab"
    case forward = "Go forward"
    case today = "Go to today"
    case day = "Day view"
    case week = "Week view"
    case month = "Month view"
    case nextPeriod = "Next calendar period"
    case previousPeriod = "Previous calendar period"
    case musicSearch = "Open Spotify search"
    case musicHome = "Go to Spotify Home"

    public var requiredBundle: String? {
        switch self {
        case .today, .day, .week, .month, .nextPeriod, .previousPeriod: "com.apple.iCal"
        case .musicSearch, .musicHome: "com.spotify.client"
        default: nil
        }
    }
}

/// Only reversible navigation can be repeated or reversed by reference.
/// Never retain text, click targets, addresses or model proposals.
public enum FollowUp: Equatable, Sendable {
    case scroll(Action.Direction)
    case measured(Action.Direction, ScrollAmount)
    case tab(next: Bool)
    case period(next: Bool)
    case musicSearch

    public init?(_ action: Action) {
        switch action {
        case .scroll(let direction): self = .scroll(direction)
        case .scrollBy(let direction, let amount): self = .measured(direction, amount)
        case .navigate(.nextTab): self = .tab(next: true)
        case .navigate(.previousTab): self = .tab(next: false)
        case .navigate(.nextPeriod): self = .period(next: true)
        case .navigate(.previousPeriod): self = .period(next: false)
        case .navigate(.musicSearch): self = .musicSearch
        default: return nil
        }
    }

    public func action(reverse: Bool) -> Action {
        switch self {
        case .scroll(let direction): .scroll((direction == .down) != reverse ? .down : .up)
        case .measured(let d, let amount): .scrollBy((d == .down) != reverse ? .down : .up, amount)
        case .tab(let next): .navigate(next != reverse ? .nextTab : .previousTab)
        case .period(let next): .navigate(next != reverse ? .nextPeriod : .previousPeriod)
        case .musicSearch: reverse ? .key(.escape) : .navigate(.musicSearch)
        }
    }
}
