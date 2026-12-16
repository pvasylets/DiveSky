import AppKit
import DiveSkyCore
import Foundation
import Testing
@testable import DiveSky

@Test func rejectsCloudModelsBeforeOpeningConnection() async {
    for name in ["remote:cloud", "remote-cloud", "bad name"] {
        await #expect(throws: DesktopError.self) {
            _ = try await OllamaPlanner.propose(model: name, instructions: "", input: "", image: nil)
        }
    }
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_TEXT_MODEL"] != nil))
func localPlannerChoosesAnObservedButton() async throws {
    let model = try #require(ProcessInfo.processInfo.environment["DIVESKY_TEXT_MODEL"])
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
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_VISION_MODEL"] != nil))
func localPlannerReadsSyntheticImage() async throws {
    let model = try #require(ProcessInfo.processInfo.environment["DIVESKY_VISION_MODEL"])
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

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_TEXT_MODEL"] != nil))
func localPlannerDraftsIntoASyntheticEditor() async throws {
    let model = try #require(ProcessInfo.processInfo.environment["DIVESKY_TEXT_MODEL"])
    let step = try await LocalPlanner().next(
        goal: "Draft one short English sentence inviting the team to a hike and insert it here. Do not send.",
        app: "Scratchpad", controls: [Control(id: 1, role: "AXTextArea", name: "Draft editor")],
        steps: [], backend: .ollama, ollamaModel: model, image: nil)
    guard case .action(.type(let text)) = step else {
        Issue.record("Expected an insertion proposal for review.")
        return
    }
    #expect(text.lowercased().contains("hik"))
    #expect(ActionReview.needsApproval(.type(text), planned: true))
}

@Test func localDraftResponsesCannotChooseActionsOrReturnTruncatedText() throws {
    func result(_ content: String, reason: String = "stop") throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "done": true, "done_reason": reason, "message": ["content": content]
        ])
    }
    let text = #"{"draft":"Hello there!"}"#
    let reply = try OllamaPlanner.decode(result(text), drafting: true)
    #expect(reply.operation == "type")
    #expect(reply.argument == "Hello there!")
    #expect(throws: DesktopError.self) {
        try OllamaPlanner.decode(result(text, reason: "length"), drafting: true)
    }
    #expect(throws: DesktopError.self) {
        try OllamaPlanner.decode(result(#"{"operation":"key","argument":"enter"}"#), drafting: true)
    }
}

@Test func localRequestScopesPrefillAndLeavesImagesOutOfDrafts() throws {
    func body(model: String, drafting: Bool) throws -> [String: Any] {
        let request = try OllamaPlanner.request(model: model, instructions: "Instructions", input: "Brief",
                                                image: "synthetic", drafting: drafting)
        #expect(request.url?.absoluteString == "http://127.0.0.1:11434/api/chat")
        let data = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
    let draft = try body(model: "qwen3-vl:2b", drafting: true)
    let messages = try #require(draft["messages"] as? [[String: Any]])
    #expect(messages.compactMap { $0["role"] as? String } == ["system", "user", "assistant"])
    #expect(messages.last?["content"] as? String == "JSON:\n")
    #expect(messages.allSatisfy { $0["images"] == nil })
    #expect(draft["think"] as? Bool == false)
    let visual = try body(model: "qwen3-vl:2b", drafting: false)
    let visualMessages = try #require(visual["messages"] as? [[String: Any]])
    #expect(visualMessages.count == 2)
    #expect(visualMessages.last?["images"] as? [String] == ["synthetic"])
    let other = try body(model: "other:2b", drafting: false)
    let standard = try #require(other["messages"] as? [[String: Any]])
    #expect(standard.count == 2)
    #expect(standard.last?["images"] as? [String] == ["synthetic"])
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_TEXT_MODEL"] != nil))
func localPlannerChoosesByLabelAcrossDifferentLists() async throws {
    let model = try #require(ProcessInfo.processInfo.environment["DIVESKY_TEXT_MODEL"])
    let planner = LocalPlanner()
    for (goal, label, expected) in [
        ("Click the Blue button.", "Blue", 9),
        ("Нажми на кнопку Черновик.", "Черновик", 4),
        ("Please click Review draft.", "Review draft", 17)
    ] {
        let options = [
            Control(id: expected, role: "AXButton", name: label),
            Control(id: 2, role: "AXButton", name: "Review calendar"),
            Control(id: 3, role: "AXButton", name: label, enabled: false)
        ]
        let step = try await planner.next(goal: goal, app: "Practice", controls: options,
                                          steps: [], backend: .ollama, ollamaModel: model, image: nil)
        guard case .action(.press(let target)) = step, target == "#\(expected)" else {
            Issue.record("Expected enabled control \(expected) in the synthetic list. Received \(step)")
            continue
        }
    }
}
