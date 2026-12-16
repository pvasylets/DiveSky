import AppKit
import Foundation
import SwiftUI
import DiveSkyCore
import Testing
@testable import DiveSky

/// Opt-in because CI can have no display or a different graphics backend.
/// A rendered SwiftUI view measures layout and drawing, not compositor latency.
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_TIME_UI"] == "1"))
@MainActor func timeThinkingAndInterruption() async throws {
    let console = ConsoleModel()
    var rendering = [Double]()
    var recognized = [Double]()
    var stopped = [Double]()
    var review = [Double]()
    var sequence = [Double]()
    var model = [Double]()
    var count = 0

    for n in 0..<32 {
        let start = ContinuousClock.now
        let activity = console.settings.planner.activity
        let backend = PlannerBackend.allCases[n % PlannerBackend.allCases.count]
        let request = ModelRequest(provider: backend, image: n % 3 == 0)
        let task = Task {
            try await activity.during(request) {
                try await Task.sleep(for: .seconds(5))
                count += 1
            }
        }
        let deadline = ContinuousClock.now + .seconds(1)
        while console.thinking == nil && .now < deadline { await Task.yield() }
        let thinking = try #require(console.thinking)
        #expect(console.showHUD && thinking.id == request.id)
        let renderer = ImageRenderer(content: ThinkingIndicator(request: thinking, suppressMotion: (n / 4).isMultiple(of: 2))
            .frame(width: n.isMultiple(of: 2) ? 256 : 330, height: 66))
        try #require(renderer.cgImage != nil)
        rendering.append(Timing.milliseconds(start.duration(to: .now)))
        let cancelling = ContinuousClock.now
        task.cancel()
        _ = await task.result
        model.append(Timing.milliseconds(cancelling.duration(to: .now)))
        #expect(!console.showHUD && console.thinking == nil)
        let approval = ReviewGate()
        let awaiting = Task {
            if try await approval.wait() { count += 1 }
        }
        while !approval.isWaiting && .now < deadline { await Task.yield() }
        try #require(approval.isWaiting)
        let decline = ContinuousClock.now
        awaiting.cancel()
        _ = await awaiting.result
        review.append(Timing.milliseconds(decline.duration(to: .now)))
        #expect(!approval.isWaiting)

        var sent = 0
        let batch = Task {
            try await DirectSequence.send([.key(.right), .key(.down)], stillInControl: { true }) { _, _ in
                sent += 1
            }
        }
        while sent == 0 && .now < deadline { await Task.yield() }
        let interrupt = ContinuousClock.now
        batch.cancel()
        _ = await batch.result
        sequence.append(Timing.milliseconds(interrupt.duration(to: .now)))
        #expect(sent == 1)

        for direct in [true, false] {
            console.input = "Show controls"
            console.run()
            try #require(console.busy)
            let cancel = ContinuousClock.now
            if direct {
                console.stop()
            } else {
                console.input = n.isMultiple(of: 2) ? "Stop scrolling." : "Please stop"
                console.run()
            }
            while console.busy && .now < deadline { await Task.yield() }
            let elapsed = Timing.milliseconds(cancel.duration(to: .now))
            if direct { stopped.append(elapsed) } else { recognized.append(elapsed) }
            try #require(!console.busy && console.pending == nil && console.firstAction == nil)
        }
    }
    #expect(count == 0)
    print("First offscreen draw ms", try #require(rendering.first))
    for (name, samples) in [("offscreen thinking", rendering),
                            ("subsequent offscreen draws", Array(rendering.dropFirst())), ("Stop callback", stopped),
                            ("recognized Stop", recognized), ("suspended planner", model),
                            ("between actions", sequence), ("pending review", review)] {
        print(name, "n", samples.count, "p95 ms", try #require(Timing.percentile(0.95, samples)),
              "max ms", try #require(samples.max()))
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_TIME_MODEL"] == "1"))
@MainActor func timeLocalPlanning() async throws {
    let model = try #require(ProcessInfo.processInfo.environment["DIVESKY_TEXT_MODEL"])
    let planner = LocalPlanner()
    var samples = [Double]()
    for i in 0...20 {
        let name = ["Practice", "Search", "Review draft", "Calendar"][i % 4]
        let options = [Control(id: 1, role: "AXButton", name: "Help"),
                       Control(id: 2, role: "AXButton", name: name)]
        let start = ContinuousClock.now
        let step = try await planner.next(goal: "Click the \(name) button.", app: "Practice",
            controls: options, steps: [], backend: .ollama, ollamaModel: model, image: nil)
        let elapsed = Timing.milliseconds(start.duration(to: .now))
        if i > 0 { samples.append(elapsed) } else { print("First request ms", elapsed) }
        guard case .action(.press("#2")) = step else { Issue.record("Wrong target at \(i)"); continue }
    }
    print("Ollama", model, "n", samples.count, "warm complete step p95 ms", try #require(Timing.percentile(0.95, samples)))
}

/// Check AppKit ordering separately from offscreen draw and compositor delay.
/// No real provider, window capture, microphone or keyboard input.
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_TIME_PANEL"] == "1"))
@MainActor func timePanelOrdering() async throws {
    _ = NSApplication.shared
    try #require(!NSScreen.screens.isEmpty)
    let console = ConsoleModel()
    let hud = SessionHUD()
    let start = ContinuousClock.now
    hud.prepare(model: console)
    let panel = try #require(hud.window)
    defer { panel.orderOut(nil) }
    print("Panel setup ms", Timing.milliseconds(start.duration(to: .now)))
    #expect(panel.styleMask.contains(.nonactivatingPanel))
    #expect(!panel.isVisible)
    console.sessionChanged = { [weak console, weak hud] in
        if let console { hud?.update(model: console) }
    }
    var samples = [Double]()
    for index in 0..<32 {
        let request = ModelRequest(provider: PlannerBackend.allCases[index % 4], image: index.isMultiple(of: 3))
        let began = ContinuousClock.now
        try await console.settings.planner.activity.during(request) {
            panel.displayIfNeeded()
            samples.append(Timing.milliseconds(began.duration(to: .now)))
            #expect(panel.isVisible && !panel.isKeyWindow)
            #expect(console.thinking == request)
        }
        #expect(!panel.isVisible && console.thinking == nil)
    }
    print("Panel ordering n", samples.count, "first ms", try #require(samples.first),
          "p95 ms", try #require(Timing.percentile(0.95, samples)), "max ms", try #require(samples.max()))
}
