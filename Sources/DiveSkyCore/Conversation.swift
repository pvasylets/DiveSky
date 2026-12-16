import Foundation

/// Only explicitly reversible navigation can be referred to across turns.
/// Never keep a literal, a UI label, a URL, a model reply or a posted action.
public struct Conversation: Sendable {
    private var trail: [FollowUp] = []
    private var lastTime: ContinuousClock.Instant?
    private var process: Int32?

    public init() {}

    public mutating func record(_ step: FollowUp, for pid: Int32, at time: ContinuousClock.Instant = .now) {
        if !valid(pid, time) { trail.removeAll() }
        process = pid
        lastTime = time
        trail = Array((trail + [step]).suffix(10))
    }

    private func valid(_ pid: Int32?, _ time: ContinuousClock.Instant) -> Bool {
        guard let lastTime, let pid, process == pid else { return false }
        return time >= lastTime && time - lastTime < .seconds(30)
    }

    public func reply(_ text: String, for pid: Int32?, at time: ContinuousClock.Instant = .now) -> Route? {
        let words = IntentRouter.replyWords(text)
        let offset: Int
        let reversed: Bool
        switch words {
        case "continue from there", "carry on", "do the last one again", "keep going that way":
            offset = 1; reversed = false
        case "go back where we were", "go back to where we were", "reverse the last move", "reverse that last move", "undo the last move":
            offset = 1; reversed = true
        case "repeat the one before that", "repeat the previous move", "do the one before that":
            offset = 2; reversed = false
        case "repeat the first move", "do the first move again":
            offset = trail.count; reversed = false
        default: return nil
        }
        guard valid(pid, time), offset > 0, offset <= trail.count else {
            return .clarify("There’s no recent navigation to repeat. Which action do you want?")
        }
        return .followUp(trail[trail.count - offset].action(reverse: reversed))
    }
}
