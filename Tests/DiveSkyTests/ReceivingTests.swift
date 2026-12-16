import AppKit
import ApplicationServices
import Testing
@testable import DiveSky

/// This fixture only accepts the disposable bundle built in this checkout.
/// Never print window text, field contents or captures.
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_PRACTICE_CI"] == "1"))
@MainActor func practiceReceivingState() async throws {
    try #require(ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true")
    try #require(AXIsProcessTrusted())
    let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent(".build/Practice.app")
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = true
    let app = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
    try #require(app.bundleIdentifier == "org.divesky.example.practice")
    try #require(app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path)
    defer { app.terminate() }
    let target = try #require(DesktopApp(app))
    let console = ConsoleModel()
    console.settings.commandsOnly = true
    console.selectedTarget = target
    let root = AXUIElementCreateApplication(target.id)
    func value(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &result) == .success else { return nil }
        return result
    }
    func matches(_ key: String, _ attribute: String, _ expected: String) -> Bool {
        guard let item = value(root, key), CFGetTypeID(item) == AXUIElementGetTypeID() else { return false }
        return value(item as! AXUIElement, attribute) as? String == expected
    }
    func verify(_ label: String, _ predicate: () -> Bool) async throws {
        let until = ContinuousClock.now + .seconds(3)
        while !predicate() && .now < until { try await Task.sleep(for: .milliseconds(20)) }
        let received = predicate()
        try #require(received, "Missing receiving state for \(label)")
    }
    try await verify("launch") { app.isActive && matches(kAXFocusedWindowAttribute, kAXTitleAttribute, "DiveSky Practice") }
    func run(_ phrase: String, cancel: Bool = false) async throws {
        try #require(app.isActive && console.target == target && !console.busy)
        console.input = phrase
        console.run()
        let deadline = ContinuousClock.now + .seconds(6)
        var reviewed = false
        while console.busy && .now < deadline {
            if let pending = console.pending {
                try #require(pending.target == target && app.isActive)
                reviewed = true
                if cancel { console.stop() } else { console.respond(true, to: pending.id) }
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(!console.busy && console.pending == nil)
        if cancel { try #require(reviewed) }
    }
    for i in 1...5 {
        let initial = "DiveSky Practice"
        let text = "sample \(i)"
        try await run("Type \(text)")
        try await verify("draft") { matches(kAXFocusedUIElementAttribute, kAXValueAttribute, text) }
        try await run("Find on this page: meteor")
        try await verify("search") { matches(kAXFocusedUIElementAttribute, kAXValueAttribute, "meteor") }
        try await run("Click Review draft", cancel: true)
        try await Task.sleep(for: .milliseconds(250))
        try await verify("cancel") { matches(kAXFocusedWindowAttribute, kAXTitleAttribute, initial) }
        try await run("Click Review draft")
        try await verify("review") {
            matches(kAXFocusedWindowAttribute, kAXTitleAttribute, "Draft review 1") &&
            matches(kAXFocusedUIElementAttribute, kAXValueAttribute, text)
        }
        try await run("Click Reset")
        try await verify("reset") {
            matches(kAXFocusedWindowAttribute, kAXTitleAttribute, initial) &&
            matches(kAXFocusedUIElementAttribute, kAXValueAttribute, "")
        }
        print("Verified Practice sequence", i)
    }
}
