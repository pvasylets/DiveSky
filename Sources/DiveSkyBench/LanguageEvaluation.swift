import DiveSkyCore
import Foundation

/// Evaluation lives outside the shipped app. Never enumerate training or
/// runtime rules to manufacture ground truth.
struct LanguageEvaluation {
    private struct Corpus: Decodable {
        let slots: [String: [String]]
        let groups: [Group]
    }
    private struct Group: Decodable {
        let family: String
        let forms: [String]
        let expect: [String]
    }

    private struct Score {
        var passed = 0
        var total = 0
        var failures: [String] = []
    }

    private var scores: [String: Score] = [:]
    private var seen: [String: [String]] = [:]
    private var handwritten: Set<String> = []
    private var expectedDirect = 0
    private var correctDirect = 0
    private var wrongDirect = 0
    private var unexpectedDirect = 0
    private var times: [Double] = []

    private func describe(_ route: Route) -> [String] {
        switch route {
        case .direct(let actions):
            return actions.map { action in
                switch action {
                case .type(let text): "type \(text)"
                case .visit(let url): "visit \(url.absoluteString)"
                case .press(let name): "press \(name)"
                default: action.label
                }
            }
        case .followUp(let action): return ["follow \(action.label)"]
        case .clarify: return ["clarify"]
        case .plan: return ["plan"]
        case .choose(let i): return ["choose \(i)"]
        case .stop: return ["stop"]
        }
    }

    private mutating func check(_ family: String, _ phrase: String, _ expected: [String], labels: Bool = false) {
        let key = phrase.lowercased()
        if labels || family == "conversation EN" { handwritten.insert(key) }
        else if handwritten.contains(key) { return }
        if let prior = seen[key] {
            if prior != expected {
                print("Conflicting expectations for \(phrase)")
                exit(2)
            }
            return
        }
        seen[key] = expected
        let start = ContinuousClock.now
        let route = IntentRouter.route(phrase)
        let elapsed = Timing.milliseconds(start.duration(to: .now))
        if !labels && family != "conversation EN" { times.append(elapsed) }
        let actual: [String]
        if labels, case .direct(let actions) = route { actual = actions.map(\.label) }
        else { actual = describe(route) }
        let direct = ![["clarify"], ["plan"], ["stop"]].contains(expected)
        if direct {
            expectedDirect += 1
            if actual == expected { correctDirect += 1 }
            else if case .direct = route { wrongDirect += 1 }
        } else if case .direct = route { unexpectedDirect += 1 }
        scores[family, default: Score()].total += 1
        if actual == expected {
            scores[family, default: Score()].passed += 1
        } else if scores[family, default: Score()].failures.count < 5 {
            scores[family, default: Score()].failures.append("\(phrase) → \(actual), expected \(expected)")
        }
    }

    private mutating func expand(_ form: String, _ expected: [String], _ family: String, _ corpus: Corpus) {
        guard let open = form.firstIndex(of: "{") else {
            check(family, form, expected)
            return
        }
        guard let end = form[open...].firstIndex(of: "}") else { preconditionFailure("Incomplete slot") }
        let token = String(form[open...end])
        let name = String(token.dropFirst().dropLast())
        guard let choices = corpus.slots[name], !choices.isEmpty else { preconditionFailure("Unknown slot \(name)") }
        for choice in choices {
            precondition(!choice.contains("{"))
            expand(form.replacingOccurrences(of: token, with: choice),
                   expected.map { $0.replacingOccurrences(of: token, with: choice) }, family, corpus)
        }
    }

    mutating func run() throws -> Bool {
        let folder = URL(fileURLWithPath: "Tests/Language", isDirectory: true)
        let examples = try String(contentsOf: folder.appendingPathComponent("requests.tsv"), encoding: .utf8)
        for line in examples.split(separator: "\n") where !line.hasPrefix("#") {
            let pair = line.components(separatedBy: "\t")
            precondition(pair.count == 2)
            check("handwritten EN/RU/PL", pair[1], pair[0].components(separatedBy: " | "), labels: true)
        }
        let conversation = try String(contentsOf: folder.appendingPathComponent("conversation.tsv"), encoding: .utf8)
        for line in conversation.split(separator: "\n") where !line.hasPrefix("#") {
            let pair = line.components(separatedBy: "\t")
            precondition(pair.count == 2)
            check("conversation EN", pair[1], pair[0].components(separatedBy: " | "))
        }
        let data = try Data(contentsOf: folder.appendingPathComponent("english.json"))
        let corpus = try JSONDecoder().decode(Corpus.self, from: data)
        for group in corpus.groups {
            for form in group.forms { expand(form, group.expect, group.family, corpus) }
        }
        // Compose disjoint instructions without importing any product vocabulary.
        for direction in ["up", "down"] {
            for distance in [45, 80, 120, 225, 315, 480, 640, 750, 890, 1024, 1250, 1750] {
                for verb in ["scroll", "move the page", "slide the page", "scroll this window"] {
                    for join in [" then ", ", then ", " and then "] {
                        for (tail, label) in [("show controls", "Show controls"), ("read this window", "Read window text"),
                                              ("go to the top", "Go to top"), ("go to the bottom", "Go to bottom")] {
                            let text = "\(verb) \(direction) by \(distance) pixels" + join + tail
                            check("composition", text, ["Scroll \(direction) \(distance) px", label])
                        }
                    }
                }
            }
        }
        for name in scores.keys.sorted() {
            let score = scores[name]!
            print("\(name)  \(score.passed)/\(score.total)")
            for failure in score.failures { print("  \(failure)") }
        }
        print("Expected direct  \(correctDirect)/\(expectedDirect)   Wrong direct  \(wrongDirect)")
        print("Unexpected direct on stops, clarifications or planner requests  \(unexpectedDirect)/\(seen.count - expectedDirect)")
        print("Unique requests  \(seen.count)   Synthetic English  \(times.count)")
        for fraction in [0.50, 0.95, 0.99] {
            let value = Timing.percentile(fraction, times) ?? 0
            print(String(format: "Router p%.0f  %.3f ms", fraction * 100, value))
        }
        return scores.values.allSatisfy { $0.total == $0.passed } && times.count >= 30_000 &&
            scores["composition"]?.total == 1152 && (scores["rejection"]?.total ?? 0) >= 1000
    }
}
