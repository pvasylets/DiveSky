import AppKit
import ClearstepCore
import Foundation
import Testing
@testable import Clearstep

@Test func rejectsCloudModelsBeforeOpeningConnection() async {
    for name in ["remote:cloud", "remote-cloud", "bad name"] {
        await #expect(throws: DesktopError.self) {
            _ = try await OllamaPlanner.propose(model: name, instructions: "", input: "", image: nil)
        }
    }
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["CLEARSTEP_TEXT_MODEL"] != nil))
func localPlannerChoosesAnObservedButton() async throws {
    let model = try #require(ProcessInfo.processInfo.environment["CLEARSTEP_TEXT_MODEL"])
    let controls = [Control(id: 1, role: "AXButton", name: "Green"),
                    Control(id: 2, role: "AXButton", name: "Blue")]
    let step = try await LocalPlanner().next(goal: "Click the Blue button.", app: "Color chooser",
                                             controls: controls, steps: [], backend: .ollama,
                                             ollamaModel: model, image: nil)
    guard case .action(.press("#2")) = step else {
        Issue.record("Expected a click on control 2, received \(step)")
        return
    }
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["CLEARSTEP_VISION_MODEL"] != nil))
func localPlannerReadsSyntheticImage() async throws {
    let model = try #require(ProcessInfo.processInfo.environment["CLEARSTEP_VISION_MODEL"])
    let image = NSImage(size: NSSize(width: 480, height: 320), flipped: false) { rect in
        NSColor.white.setFill()
        rect.fill()
        NSColor.red.setFill()
        NSBezierPath(ovalIn: rect.insetBy(dx: 120, dy: 40)).fill()
        return true
    }
    let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
    let jpeg = try #require(WindowReader.Frame(windowID: 0, bounds: .zero, image: cgImage).jpeg)
    let step = try await LocalPlanner().next(goal: "What color is the circle? Answer in English with one word.",
                                             app: "Canvas", controls: [], steps: [], backend: .ollama,
                                             ollamaModel: model, image: jpeg)
    guard case .answer(let reply) = step, reply.lowercased().contains("red") else {
        Issue.record("Expected the color of the circle, received \(step)")
        return
    }
}
