// Compare spoken command outputs against explicit operations. No execution,
// account access, permissions, microphone or model calls.
import Foundation

let names = ["GitHub", "LinkedIn", "Spotify", "Instagram", "X", "Safari", "Calendar",
             "Opera Air", "YouTube", "TextEdit", "Finder", "Maps", "Reddit", "Google Chrome"]

func correct(_ n: Int, _ text: String) -> Bool {
    let result = IntentRouter.route(text, previous: .scroll(.down), spoken: true)
    if n < names.count {
        guard let expected = CommandParser.parse("open " + names[n]) else { return false }
        if case .open = expected, case .direct(let actions) = result,
           actions.count == 1, case .open(let name) = actions.first {
            return name.lowercased().filter { !$0.isWhitespace } == names[n].lowercased().filter { !$0.isWhitespace }
        }
        return result == .direct([expected])
    }
    switch n {
    case 14: return result == .direct([.scroll(.down)])
    case 15: return result == .followUp(.scrollBy(.down, .small))
    case 16: return result == .direct([.scrollBy(.up, .small)])
    case 17: return result == .direct([.surface(.compose)])
    case 18, 19, 30, 31:
        var draft = Dictation(editor: UUID())
        draft.change(to: "We ship on Friday.")
        draft.change(to: "Friday is release day. Ready?", revision: true)
        let reply = draft.hear(text)
        if n == 18 { return reply == .updated && draft.text == "Friday is release day. Ready?\n\n" }
        if n == 19 { return reply == .paused }
        if n == 30 { return reply == .revise(text) }
        return reply == .updated && draft.text == "We ship on Friday. Ready?"
    case 20: return result == .direct([.navigate(.nextTab)])
    case 21: return result == .direct([.scroll(.down), .scroll(.down)])
    case 22: return result == .direct([.scrollBy(.up, .half)])
    case 23: return result == .direct([.navigate(.previousTab)])
    case 24:
        if result == .direct([.surface(.search)]) { return true }
        guard case .direct(let steps) = result, steps.count == 1, case .press(let name) = steps.first else { return false }
        let search = Control(id: 1, role: "AXTextField", name: "Search")
        return ControlQuery(name).resolve(among: [search]) == .found(search)
    case 25: return result == .direct([.inspect])
    case 26: return result == .direct([.navigate(.top)])
    case 27: return result == .direct([.key(.newDocument)])
    case 28: return result == .direct([.key(.left), .key(.right)])
    case 29: return result == .stop
    default: return false
    }
}

func rows(_ path: String) throws -> [String: String] {
    var output: [String: String] = [:]
    for line in try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n") {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        let name = String(fields[0])
        precondition(output[name] == nil && [2, 3, 6].contains(fields.count))
        output[name] = String(fields[fields.count == 6 ? 5 : 1])
    }
    return output
}

let expected = try rows(".build/speech/reference.tsv")
precondition(expected.count == 216)
for path in CommandLine.arguments.dropFirst() {
    let observed = try rows(path)
    for noise in [false, true] {
        let keys = expected.keys.filter { $0.hasSuffix("-noise") == noise }
        if noise && path.hasSuffix("/timing.tsv") { continue }
        if !noise && path.hasSuffix("/timing-noise.tsv") { continue }
        var missed = [String]()
        var missedNames = 0
        for key in keys.sorted() {
            let number = Int(key.split(separator: "-")[1])!
            if number >= 32 { continue }
            if !correct(number, observed[key] ?? "") {
                missed.append(key)
                if number < 14 { missedNames += 1 }
            }
        }
        print(path, noise ? "15dB" : "quiet", "commands \(96 - missed.count)/96, names \(42 - missedNames)/42")
        if !missed.isEmpty { print("Missed", missed.joined(separator: " ")) }
    }
}
