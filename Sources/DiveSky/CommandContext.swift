import DiveSkyCore

/// The latest navigation or an exclusive list of choices for immediate replies.
/// A choice retains the observed controls, never the rest of a command chain.
struct CommandContext {
    enum Content {
        case navigation(FollowUp)
        case choices([Control])
    }

    private let pid: Int32
    private let created: ContinuousClock.Instant
    private let content: Content

    init(_ content: Content, pid: Int32, now: ContinuousClock.Instant = .now) {
        self.pid = pid
        self.created = now
        self.content = content
    }

    func valid(for process: Int32?, at now: ContinuousClock.Instant) -> Bool {
        pid == process && now >= created && now - created < .seconds(30)
    }

    var navigation: FollowUp? {
        if case .navigation(let step) = content { return step }
        return nil
    }

    var prompt: String? {
        guard case .choices(let options) = content else { return nil }
        let labels = options.enumerated().map { index, control in
            let name = control.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return "\(index + 1). \(control.role.dropFirst(2)) · \(name)"
        }
        return (["Which one? Try “the second one” or “вторую”."] + labels).joined(separator: "\n")
    }

    func choice(_ position: Int) -> Control? {
        guard case .choices(let options) = content, position > 0, position <= options.count else { return nil }
        return options[position - 1]
    }
}
