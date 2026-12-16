/// A reply can change the amount of an earlier scroll without supplying
/// a direction. It cannot inherit a click, key combination or text value.
enum NavigationReply {
    case repeatStep, reverse, resize(ScrollAmount), continueScroll

    private static let repeatRequest = WholePhrase(#"(?:(?:do|try|repeat|repeating|run|make) )?(?:(?:it|this|that|the same|the same thing|it the same way|that the same way|the last (?:one|step|move)|that last (?:one|step|move)) )?(?:once again|one more time|again|once more|another time|all over again)|(?:repeat|repeating|redo|do) (?:it|that|the same|the last (?:one|step|move))"#)
    private static let reverseRequest = WholePhrase(#"(?:(?:this time |do |go |move |go back |move back )?(?:in )?(?:the )?(?:exact )?(?:other way|opposite(?: way| direction)?)|reverse (?:that|the|this)(?: last)? (?:move|step|action)|undo the last move)"#)
    private static let tabReturn = WholePhrase(#"(?:(?:go|take me|switch|bring me|get me) back to (?:the |my )?(?:tab|one) (?:i|we) (?:was|were) (?:just )?(?:on|using|in)(?: before| earlier)?|(?:take me |go )?back one tab the other way|(?:undo|reverse) (?:that|the|this)(?: last)? tab (?:switch|change))"#)
    private static let sameWay = WholePhrase(#"(?:(?:keep going|continue|carry on|one more time) (?:in (?:the same|that) direction|(?:the same|that) way)|(?:one more|another one) (?:just )?like (?:this|that))"#)
    private static let reverseScroll = WholePhrase(#"(?:(?:undo|reverse) (?:the |that |this )?(?:last |previous )?scroll|(?:go |move |scroll )?back(?: up)?(?: by)? (?:the same (?:amount|distance)|that much))"#)
    private static let smaller = WholePhrase(#"(?:(?:go|scroll|move|continue|keep scrolling|keep going|carry on) )?(?:just )?(?:a |one )?(?:tiny |little |small )?(?:bit|little|touch|smidge|tad|notch|fraction|little bit) (?:further|farther|more)"#)
    private static let distance = WholePhrase(#"(?:(?:go|move|scroll|continue|keep going|keep scrolling)(?: for| by)? )?(another (?:half (?:a )?page|[a-z0-9 -]+ (?:pixels?|px))|[a-z0-9 -]+ (?:pixels?|px) (?:more|further|farther)|half (?:a )?page(?: more| further| farther)?)"#)
    private static let adjusted = WholePhrase(#"(?:(?:no|actually|sorry),? )?(?:(?:make (?:it|that)|i meant|only|just) )?(half (?:a )?(?:page|screen)|[a-z0-9 -]+ ?(?:pixels?|px))(?: this time| instead)?"#)
    private static let explicitDirection = WholePhrase(#"(?:the )?same (?:amount|distance),? (?:but )?(?:going )?(up|down)(?:wards?)?"#)

    /// These phrases depend on a previous operation. A missing or
    /// incompatible referent must never become a guessed default direction.
    static func contextual(_ words: String, previous: FollowUp?) -> Route? {
        let missing = Route.clarify("What should I repeat or reverse?")
        func repeatStep(_ reverse: Bool) -> Route {
            guard let previous else { return missing }
            return .followUp(previous.action(reverse: reverse))
        }
        if let amount = adjusted.capture(words) {
            if ["half a screen", "half a page", "half screen", "half page"].contains(amount) {
                guard let direction = previous?.scrollDirection else { return missing }
                return .followUp(.scrollBy(direction, .half))
            }
            if let adjustment = parse("another " + amount) {
                guard let action = adjustment.resolve(previous) else { return missing }
                return .followUp(action)
            }
        }
        if repeatRequest.match(words) != nil || sameWay.match(words) != nil || ["carry on", "continue from there"].contains(words) {
            return repeatStep(false)
        }
        if reverseRequest.match(words) != nil { return repeatStep(true) }
        if tabReturn.match(words) != nil {
            guard case .tab = previous else { return missing }
            return repeatStep(true)
        }
        if ["one more tab the same way", "another tab in that direction", "one more tab in the same direction"].contains(words) {
            guard case .tab = previous else { return missing }
            return repeatStep(false)
        }
        if reverseScroll.match(words) != nil || ["back the other way by that much", "and the same amount in reverse", "the same distance in reverse", "scroll the other way", "scroll the same way"].contains(words) {
            guard previous?.scrollDirection != nil else { return missing }
            return repeatStep(words != "scroll the same way")
        }
        if let direction = explicitDirection.capture(words) {
            guard let last = previous?.scrollDirection else { return missing }
            return repeatStep((direction == "up") != (last == .up))
        }
        if smaller.match(words) != nil {
            guard let direction = previous?.scrollDirection else { return missing }
            return .followUp(.scrollBy(direction, .small))
        }
        if let requested = distance.capture(words), requested != words || words.hasSuffix(" farther") {
            guard let direction = previous?.scrollDirection else { return missing }
            if requested.contains("half") { return .followUp(.scrollBy(direction, .half)) }
            let normalized = requested.replacingOccurrences(of: "farther", with: "further")
            guard let action = parse(normalized)?.resolve(previous) else { return missing }
            return .followUp(action)
        }
        return nil
    }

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
        case "another half screen", "another half a screen", "half a screen more", "half a page more", "another half page", "another half a page", "half a page further":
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
