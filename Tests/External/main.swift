// Compiled against either the reference or candidate DiveSkyCore.
// There is no app, network provider or event dispatcher in this executable.
import Foundation

struct Example: Decodable {
    let source: String
    let text: String
    let intent: String
    let target: String
    let role: String
    let shape: String

    func matches(_ steps: [Action]) -> Bool {
        // Action.surface is absent from older reference checkouts.
        let siteSearch = steps.count == 2 && steps.first?.label == "Focus site search" && steps.last == .type(target)
        if intent == "type", siteSearch {
            return shape.contains("search ")
        }
        if intent == "siteSearch" { return siteSearch }
        guard steps.count == 1, let step = steps.first else { return false }
        switch (intent, step) {
        case ("tapFamily", .press): return true
        case ("app", .open(let name)): return name.lowercased() == target.lowercased()
        case ("type", .type(let value)): return value == target
        case ("back", .key(.goBack)): return true
        case ("down", .scroll(.down)): return true
        case ("up", .scroll(.up)): return true
        case ("control", .press(let raw)):
            let query = ControlQuery(raw)
            let control = Control(id: 1, role: role, name: target)
            guard !query.isReference, query.spatial == nil,
                  query.label == CommandParser.canonical(target),
                  query.resolve(among: [control]) == .found(control) else { return false }
            if role == "AXButton" || role == "AXTextField" || role == "AXTab" {
                let other = Control(id: 2, role: "AXLink", name: target)
                return query.resolve(among: [other, control]) == .found(control)
            }
            return true
        default: return false
        }
    }
}

struct Count {
    var total = 0
    var exact = 0
    var incorrectDirect = 0
    var abstained = 0
}

let decoder = JSONDecoder()
var groups: [String: Count] = [:]
var times: [Double] = []
var shapes = Set<String>()
var misses: [String: Int] = [:]
while let line = readLine() {
    let e = try decoder.decode(Example.self, from: Data(line.utf8))
    let start = ContinuousClock.now
    let route = IntentRouter.route(e.text)
    times.append(Timing.milliseconds(start.duration(to: .now)))
    let group = e.source + "/" + e.intent
    shapes.insert(group + "/" + e.shape)
    let success: Bool
    let direct: Bool
    switch route {
    case .direct(let steps):
        success = e.matches(steps)
        direct = true
    case .plan, .clarify:
        success = e.intent == "abstain"
        direct = false
    default:
        success = false
        direct = true
    }
    for key in [group, "all"] {
        groups[key, default: Count()].total += 1
        if success { groups[key, default: Count()].exact += 1 }
        else if direct { groups[key, default: Count()].incorrectDirect += 1 }
        else { groups[key, default: Count()].abstained += 1 }
    }
    if !success { misses[group + "/" + e.shape, default: 0] += 1 }
}
guard !times.isEmpty else { fatalError("Missing external evaluation cases") }
print("source/intent    expected/total    wrong direct    other abstentions")
for key in groups.keys.sorted() {
    let c = groups[key]!
    print("\(key)  \(c.exact)/\(c.total)  \(c.incorrectDirect)  \(c.abstained)")
}
print("Distinct masked forms: \(shapes.count)")
if CommandLine.arguments.contains("--diagnose") {
    for pair in misses.sorted(by: { $0.value > $1.value }).prefix(30) {
        print("\(pair.value) × \(pair.key)")
    }
}
print(String(format: "p95 %.3f ms", Timing.percentile(0.95, times) ?? 0))
