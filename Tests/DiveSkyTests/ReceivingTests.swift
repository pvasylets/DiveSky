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
    try await verify("editable launch focus") {
        matches(kAXFocusedUIElementAttribute, kAXRoleAttribute, "AXTextArea") ||
        matches(kAXFocusedUIElementAttribute, kAXRoleAttribute, "AXTextField")
    }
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
        if console.isError {
            let category = [DesktopError.window, .focus, .stale, .foreground, .intervened, .permission]
                .firstIndex { $0.localizedDescription == console.status }
            print("Practice action rejected, category", category ?? -1)
        }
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

/// Chrome has an empty profile and a local-only document. The document
/// updates its title on actual scroll and key events, never on dispatch.
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_CHROME_CI"] == "1"))
@MainActor func chromeReceivingState() async throws {
    try #require(ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true")
    try #require(AXIsProcessTrusted())
    let chrome = URL(fileURLWithPath: "/Applications/Google Chrome.app")
    try #require(FileManager.default.fileExists(atPath: chrome.path))
    try #require(NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").isEmpty)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    let page = directory.appendingPathComponent("trial.html")
    try """
    <!doctype html><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'">
    <title>Trial Ready</title><style>body{height:9000px}</style>
    <p>Isolated navigation practice</p>
    <script>
    let keys=0;
    addEventListener("scroll",()=>{document.title=scrollY>0?"Trial Moved":"Trial Home"});
    addEventListener("keydown",event=>{
      if(event.key==="ArrowRight"){event.preventDefault();document.title="Trial Key "+(++keys)}
    });
    </script>
    """.write(to: page, atomically: true, encoding: .utf8)
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = true
    config.arguments = ["--user-data-dir=" + directory.appendingPathComponent("profile").path,
        "--no-first-run", "--no-default-browser-check", "--disable-background-networking", "--disable-sync",
        "--disable-component-update", "--host-resolver-rules=MAP * ~NOTFOUND", "--force-renderer-accessibility",
        page.absoluteString]
    let app = try await NSWorkspace.shared.openApplication(at: chrome, configuration: config)
    try #require(app.bundleIdentifier == "com.google.Chrome")
    defer { app.terminate() }
    let target = try #require(DesktopApp(app))
    let desktop = Desktop()
    let console = ConsoleModel()
    console.settings.commandsOnly = true
    console.selectedTarget = target
    func waitForTitle(_ prefix: String, timeout: Int = 3) async throws {
        let until = ContinuousClock.now + .seconds(timeout)
        while .now < until {
            if app.isActive, let title = try? await desktop.windowTitle(target), title.hasPrefix(prefix) { return }
            try await Task.sleep(for: .milliseconds(30))
        }
        throw DesktopError.unsupported("Missing synthetic title marker: " + prefix)
    }
    try await waitForTitle("Trial Ready", timeout: 15)
    for i in 1...5 {
        for (command, marker) in [("Scroll down 400 pixels", "Trial Moved"), ("Go to the top", "Trial Home"),
                                  ("Press right arrow", "Trial Key \(3*i-2)"),
                                  ("Press right arrow", "Trial Key \(3*i-1)"),
                                  ("Press right arrow", "Trial Key \(3*i)")] {
            try #require(app.isActive && console.target == target)
            let start = ContinuousClock.now
            console.input = command
            console.run()
            let deadline = start + .seconds(4)
            while console.busy && .now < deadline {
                try #require(console.pending == nil)
                try await Task.sleep(for: .milliseconds(10))
            }
            try #require(!console.busy)
            if console.isError {
                let category = [DesktopError.window, .focus, .stale, .foreground, .intervened, .permission]
                    .firstIndex { $0.localizedDescription == console.status }
                print("Chrome action rejected, category", category ?? -1)
            }
            try await waitForTitle(marker)
            print("Chrome marker", marker, "observed after", start.duration(to: .now))
        }
    }
}
