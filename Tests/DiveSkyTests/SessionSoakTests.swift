import Foundation
import Testing
import DiveSkyCore
@testable import DiveSky

/// Exercises scheduling, cancellation, bounded activity, routing and the
/// no-target recovery path. No user windows, microphone or network access.
@Test @MainActor func isolatedConsoleSoak() async throws {
    let long = ProcessInfo.processInfo.environment["DIVESKY_SOAK"] == "1"
    let end = ContinuousClock.now + (long ? .seconds(7200) : .zero)
    let console = ConsoleModel()
    let inputs = ["show controls", "next tab", "scroll down 120 pixels", "don't click that",
                  "stop", "type stop and click", "go to the top", "again", "read window", "scroll up"]
    var count = 0
    repeat {
        try #require(console.target == nil)
        console.input = inputs[count % inputs.count]
        console.run()
        if count.isMultiple(of: 7) { console.stop() }
        let deadline = ContinuousClock.now + .seconds(2)
        while console.busy && .now < deadline { try await Task.sleep(for: .milliseconds(5)) }
        try #require(!console.busy && console.pending == nil && console.disclosure == nil)
        try #require(console.firstAction == nil && console.records.count <= 40)
        count += 1
        if long {
            if count.isMultiple(of: 100) { print("Console soak · \(count) requests") }
            try await Task.sleep(for: .seconds(4))
        }
    } while count < 60 || ContinuousClock.now < end
    #expect(!long || count >= 1000)
    print("Isolated console · \(count) requests")
}
