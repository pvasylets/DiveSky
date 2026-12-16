/// A reply can change the amount of an earlier scroll without supplying
/// a direction. It cannot inherit a click, key combination or text value.
enum NavigationReply {
    case repeatStep, reverse, resize(ScrollAmount), continueScroll

    static func parse(_ words: String) -> Self? {
        switch words {
        case "do it again", "do that once more", "repeat", "another one", "same again",
             "same direction", "again", "one more time", "once more", "repeat that", "do that again",
             "keep going", "do the same thing", "same thing again", "one more", "same way",
             "еще раз", "повтори", "еще", "powtorz", "jeszcze raz", "ponownie":
            return .repeatStep
        case "reverse that", "the opposite way", "opposite direction", "back", "go the other way",
             "the other way", "go the opposite direction", "in reverse", "in the other direction",
             "обратно", "вернись обратно", "в обратную сторону", "w druga strone", "w przeciwnym kierunku":
            return .reverse
        case "a bit more", "a little more", "a little bit more", "a bit further", "a little further",
             "a little farther", "a touch more", "a tiny bit more", "еще чуть-чуть", "jeszcze troche":
            return .resize(.small)
        case "half a page more", "another half page", "another half a page", "half a page further":
            return .resize(.half)
        case "keep scrolling", "continue scrolling":
            return .continueScroll
        default:
            guard words.hasPrefix("another ") || words.hasSuffix(" more") || words.hasSuffix(" further") else { return nil }
            var tokens = words.split(separator: " ").map(String.init)
            if tokens.first == "another" { tokens.removeFirst() }
            else { tokens.removeLast() }
            guard let measurement = ScrollParameters(&tokens), tokens.isEmpty, measurement.count == 1,
                  let pixels = measurement.pixels else { return nil }
            return .resize(.pixels(pixels))
        }
    }

    func resolve(_ context: FollowUp?) -> Action? {
        switch self {
        case .repeatStep: return context?.action(reverse: false)
        case .reverse: return context?.action(reverse: true)
        case .resize(let amount):
            guard let direction = context?.scrollDirection else { return nil }
            return .scrollBy(direction, amount)
        case .continueScroll:
            guard context?.scrollDirection != nil else { return nil }
            return context?.action(reverse: false)
        }
    }
}

private extension FollowUp {
    var scrollDirection: Action.Direction? {
        switch self {
        case .measured(let d, _), .scroll(let d): d
        default: nil
        }
    }
}
