import DiveSkyCore
import Foundation

if CommandLine.arguments.contains("--language") {
    var evaluation = LanguageEvaluation()
    exit(try evaluation.run() ? 0 : 1)
}

let controls = (1...120).map { Control(id: $0, role: "AXButton", name: "Action \($0)") }
let clock = ContinuousClock()
var samples: [Double] = []
for _ in 0..<1200 {
    let duration = clock.measure {
        guard case .press(let query) = CommandParser.parse("click Action 116"),
              case .found(let result) = ControlMatcher.match(query, among: controls),
              result.id == 116 else {
            fatalError("The benchmark failed to resolve the requested control")
        }
    }
    samples.append(Timing.milliseconds(duration))
}
let warm = Array(samples.dropFirst(200))
for (label, fraction) in [("p50", 0.50), ("p95", 0.95), ("p99", 0.99)] {
    let value = Timing.percentile(fraction, warm) ?? 0
    print("Parse and match 120 controls, \(label): \(String(format: "%.3f", value)) ms")
}
print("1000 measured iterations. Excludes speech, model, accessibility IPC and app rendering.")

let phrases = ["Can you open GitHub?", "покажи следующую неделю", "пролистай ленту вниз",
               "Open Spotify then search", "go to the top", "прочти, что на экране",
               "напечатай Доброе утро!", "next tab", "влево затем вниз", "scroll down then back"]
var routes: [Double] = []
for i in 0..<1200 {
    let phrase = phrases[i % phrases.count]
    let duration = clock.measure {
        guard case .direct = IntentRouter.route(phrase) else {
            fatalError("Expected direct route for \(phrase)")
        }
    }
    routes.append(Timing.milliseconds(duration))
}
for (label, fraction) in [("p50", 0.50), ("p95", 0.95), ("p99", 0.99)] {
    let value = Timing.percentile(fraction, Array(routes.dropFirst(200))) ?? 0
    print("Route a conversational command, \(label): \(String(format: "%.3f", value)) ms")
}
