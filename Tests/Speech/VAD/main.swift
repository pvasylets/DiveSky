// Feed the production detector at deterministic virtual times without STT.
// Report early closes and timeouts separately from successful endpoints.
import Foundation

struct Trial {
    var cuts = 0
    var missing = 0
    var delays = [Double]()
}
let expected = CommandLine.arguments.contains("--synthetic") ? 108 : 73
var powers: [(String, Int, [Float])] = []
while let line = readLine() {
    let parts = line.split(separator: " ")
    powers.append((String(parts[0]), Int(parts[1])!, parts.dropFirst(2).map { Float($0)! }))
}
for dictating in [false, true] {
    for label in ["quiet", "15dB"] {
        var trial = Trial()
        for (condition, last, blocks) in powers where condition == label {
            let start = ContinuousClock.now
            var detector = SpeechActivity(now: start)
            let turn = VoiceTurn()
            var closed = false
            for (i, power) in blocks.enumerated() {
                let t = start + .milliseconds(32 * (i + 1))
                detector.observe(power: power, seconds: 0.032, at: t)
                if turn.isReady(at: t, lastSound: detector.lastSound,
                                heardSpeech: detector.heardSpeech, dictating: dictating) {
                    let delay = 32 * (i + 1 - last)
                    if delay < 0 { trial.cuts += 1 } else { trial.delays.append(Double(delay)) }
                    closed = true
                    break
                }
            }
            if !closed { trial.missing += 1 }
        }
        precondition(trial.cuts + trial.missing + trial.delays.count == expected)
        print(label, dictating ? "dictation" : "command", "cuts", trial.cuts,
              "timeouts", trial.missing, "completed", trial.delays.count,
              "completed p95 ms", Timing.percentile(0.95, trial.delays) ?? -1)
    }
}
