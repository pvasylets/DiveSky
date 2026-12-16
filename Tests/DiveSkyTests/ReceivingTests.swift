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
        if console.isError {
            let category = [DesktopError.window, .focus, .stale, .foreground, .intervened, .permission]
                .firstIndex { $0.localizedDescription == console.status }
            print("Practice action rejected, category", category ?? -1)
        }
        if cancel { try #require(reviewed) }
    }
    try await run("Click Draft editor")
    try await verify("explicit draft focus") {
        matches(kAXFocusedUIElementAttribute, kAXRoleAttribute, "AXTextArea") ||
        matches(kAXFocusedUIElementAttribute, kAXRoleAttribute, "AXTextField")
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

    // Move focus with Practice's own Find button while draft consent is open.
    try await run("Start dictation")
    try #require(console.draft?.active == true)
    try await run("Practice only.")
    console.input = "Insert draft"
    console.run()
    try await verify("pending insertion") { console.pending != nil }
    let pending = try #require(console.pending)
    try #require(pending.action == .type("Practice only.") && pending.target == target)
    let other = ConsoleModel()
    other.settings.commandsOnly = true
    other.selectedTarget = target
    other.input = "Find on this page: sentinel"
    other.run()
    try await verify("alternate field") {
        !other.busy && matches(kAXFocusedUIElementAttribute, kAXValueAttribute, "sentinel")
    }
    console.respond(true, to: pending.id)
    try await verify("stale editor refusal") { !console.busy && console.isError && console.draft != nil }
    try #require(matches(kAXFocusedUIElementAttribute, kAXValueAttribute, "sentinel"))
    try await run("Click Draft editor")
    try await verify("original field unchanged") { matches(kAXFocusedUIElementAttribute, kAXValueAttribute, "") }
    print("Verified stale editor rejection")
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
    let page = try navigationFixture()
    let directory = page.deletingLastPathComponent()
    let other = try navigationFixture()
    let process = Process()
    process.executableURL = chrome.appendingPathComponent("Contents/MacOS/Google Chrome")
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    process.arguments = ["--user-data-dir=" + directory.appendingPathComponent("profile").path,
        "--no-first-run", "--use-mock-keychain", "--no-default-browser-check", "--disable-background-networking", "--disable-sync",
        "--disable-component-update", "--host-resolver-rules=MAP * ~NOTFOUND", "--force-renderer-accessibility",
        page.absoluteString, other.absoluteString]
    try process.run()
    defer { if process.isRunning { process.terminate() } }
    let startupDeadline = ContinuousClock.now + .seconds(15)
    var launched: NSRunningApplication?
    while process.isRunning && .now < startupDeadline {
        if let candidate = NSRunningApplication(processIdentifier: process.processIdentifier),
           candidate.bundleIdentifier == "com.google.Chrome", candidate.isFinishedLaunching {
            launched = candidate
            break
        }
        try await Task.sleep(for: .milliseconds(100))
    }
    let app = try #require(launched)
    _ = app.activate()
    try await checkNavigation(app)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_SAFARI_CI"] == "1"))
@MainActor func safariReceivingState() async throws {
    try #require(ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true")
    try #require(AXIsProcessTrusted())
    try #require(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Safari").isEmpty)
    let page = try navigationFixture()
    let app = try await NSWorkspace.shared.open([page],
        withApplicationAt: URL(fileURLWithPath: "/Applications/Safari.app"), configuration: NSWorkspace.OpenConfiguration())
    try #require(app.bundleIdentifier == "com.apple.Safari")
    defer { app.terminate() }
    try await checkNavigation(app)
}

private func navigationFixture() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    let page = directory.appendingPathComponent("trial.html")
    try """
    <!doctype html><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'">
    <title>Trial Loading</title><style>body{height:9000px}</style>
    <p>Isolated navigation practice</p>
    <script>
    let keys=0;
    requestAnimationFrame(()=>requestAnimationFrame(()=>{document.title="Trial Ready!"}));
    addEventListener("scroll",()=>{
      document.title=scrollY>0?"Trial Moving":"Trial Home!";
      if(scrollY>0)setTimeout(()=>{
        const before=document.body.offsetHeight;
        const section=document.createElement("section");
        section.textContent="Additional local items";
        document.body.append(section);
        document.body.style.height=(before+400)+"px";
        if(scrollY>0 && section.isConnected && document.body.offsetHeight>before)document.title="Trial Moved!";
      },80);
    });
    addEventListener("keydown",event=>{
      if(event.key==="ArrowRight"){event.preventDefault();document.title="Trial Key "+(++keys)+"!"}
    });
    </script>
    """.write(to: page, atomically: true, encoding: .utf8)
    return page
}

@MainActor private func checkNavigation(_ app: NSRunningApplication) async throws {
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
    try await waitForTitle("Trial Ready!", timeout: 15)
    // The title can precede the document and its AX hit-test tree.
    try await Task.sleep(for: .milliseconds(500))
    for i in 1...5 {
        var steps = [("Scroll down 400 pixels", "Trial Moved"), ("Go to the top", "Trial Home"),
                                  ("Press right arrow", "Trial Key \(3*i-2)"),
                                  ("Press right arrow", "Trial Key \(3*i-1)"),
                                  ("Press right arrow", "Trial Key \(3*i)")]
        if target.bundle == "com.google.Chrome" {
            steps += [("Next tab", "Trial Ready"), ("Previous tab", "Trial Key \(3*i)")]
        }
        for (command, marker) in steps {
            try await waitForTitle("Trial ")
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
                try diagnoseHit(target.id)
                print("Browser action rejected, category", category ?? -1,
                      "covered", console.status.hasPrefix("The scrolling area is covered"))
            }
            try await waitForTitle(marker + "!")
            print(target.bundle, "marker", marker, "observed after", start.duration(to: .now))

        }
    }
}

/// Only open a new, empty, uniquely named file on the disposable runner.
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_TEXTEDIT_CI"] == "1"))
@MainActor func textEditReceivingState() async throws {
    try #require(ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true")
    try #require(AXIsProcessTrusted())
    try #require(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").isEmpty)
    for i in 1...5 {
        try await checkTextEditFile(i)
    }
}

@MainActor private func checkTextEditFile(_ i: Int) async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
    try Data().write(to: file, options: .withoutOverwriting)
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = true
    let app = try await NSWorkspace.shared.open([file],
        withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: config)
    try #require(app.bundleIdentifier == "com.apple.TextEdit")
    defer { app.terminate() }
    let target = try #require(DesktopApp(app))
    let desktop = Desktop()
    let console = ConsoleModel()
    console.settings.commandsOnly = true
    console.selectedTarget = target
    let root = AXUIElementCreateApplication(target.id)
    func contains(_ expected: String) -> Bool {
        var item: CFTypeRef?
        var text: CFTypeRef?
        guard AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &item) == .success,
              let item, CFGetTypeID(item) == AXUIElementGetTypeID(),
              AXUIElementCopyAttributeValue(item as! AXUIElement, kAXValueAttribute as CFString, &text) == .success
        else { return false }
        return text as? String == expected
    }
    func checkDocument() async throws {
        let title = try await desktop.windowTitle(target)
        let sameFile = title?.contains(file.deletingPathExtension().lastPathComponent) == true
        try #require(sameFile && app.isActive && console.target == target)
    }
    let launch = ContinuousClock.now + .seconds(10)
    while .now < launch {
        if (try? await desktop.windowTitle(target))?.contains(file.deletingPathExtension().lastPathComponent) == true && app.isActive && contains("") { break }
        try await Task.sleep(for: .milliseconds(100))
    }
    try await checkDocument()
    try #require(contains(""))
    let sentence = "The gate opens Friday."
    var approvals = 0
    for phrase in ["Start dictation", sentence, "Replace Friday with Monday", "Undo that", "Insert draft", "Undo"] {
        try await checkDocument()
        console.input = phrase
        console.run()
        let deadline = ContinuousClock.now + .seconds(5)
        while console.busy && .now < deadline {
            if let pending = console.pending {
                try await checkDocument()
                try #require(pending.target == target)
                if phrase == "Insert draft" {
                    try #require(pending.action == .type(sentence) && contains(""))
                    approvals += 1
                } else { try #require(phrase == "Undo") }
                console.respond(true, to: pending.id)
            }
            try await Task.sleep(for: .milliseconds(15))
        }
        if console.isError {
            let failures = [DesktopError.window, .focus, .stale, .foreground, .intervened, .permission]
            let known = failures.firstIndex { $0.localizedDescription == console.status }
            let reason = ["The active app", "macOS declined", "Another app", "Timed out", "Accessibility",
                          "Could not", "Insertion", "This editor", "Direct commands", "The target app",
                          "Focus the intended", "Place the cursor", "This field", "Command paused"]
                .firstIndex { console.status.hasPrefix($0) }
            print("TextEdit failure", phrase, "category", known ?? -1, "reason", reason ?? -1,
                  "received", contains(sentence), "still active", app.isActive)
        }
        try #require(!console.busy && !console.isError)
        switch phrase {
        case "Start dictation": try #require(console.draft?.active == true)
        case "Replace Friday with Monday": try #require(console.draft?.text == "The gate opens Monday.")
        case "Insert draft":
            while .now < deadline && !contains(sentence) { try await Task.sleep(for: .milliseconds(30)) }
            try await checkDocument()
            try #require(console.draft == nil && contains(sentence))
        case "Undo":
            while .now < deadline && !contains("") { try await Task.sleep(for: .milliseconds(30)) }
            try #require(contains(""))
        default: try #require(console.draft?.text == sentence && contains(""))
        }
    }
    try #require(approvals == 1)
    print("Verified TextEdit sequence", i)
    app.terminate()
    let close = ContinuousClock.now + .seconds(5)
    while !app.isTerminated && .now < close { try await Task.sleep(for: .milliseconds(50)) }
    try #require(app.isTerminated)
}

/// Report only AX status and identity comparisons for the synthetic page.
private func diagnoseHit(_ pid: pid_t) throws {
    let root = AXUIElementCreateApplication(pid)
    var raw: CFTypeRef?
    guard AXUIElementCopyAttributeValue(root, kAXFocusedWindowAttribute as CFString, &raw) == .success,
          let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return }
    let window = raw as! AXUIElement
    let frame = try AXGeometry.frame(window)
    var hit: AXUIElement?
    let status = AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(frame.midX),
        Float(frame.minY + frame.height * 0.72), &hit)
    print("System hit result", status.rawValue)
    if hit == nil {
        let local = AXUIElementCopyElementAtPosition(root, Float(frame.midX), Float(frame.minY + frame.height * 0.72), &hit)
        print("Application hit result", local.rawValue)
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                              kCGNullWindowID) as? [[String: Any]] ?? []
        for item in list {
            guard let bounds = item[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.contains(CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.72)) else { continue }
            print("Top same process", item[kCGWindowOwnerPID as String] as? Int32 == pid, "same bounds", rect == frame)
            break
        }
    }
    guard let hit else { return }
    var owner: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(hit, kAXWindowAttribute as CFString, &owner)
    var process: pid_t = 0
    AXUIElementGetPid(hit, &process)
    print("Same process", process == pid, "window result", result.rawValue, "same owner", owner.map { CFEqual($0, window) } == true)
    var current = hit
    for _ in 0..<32 {
        if CFEqual(current, window) { print("Confirmed ancestor"); return }
        var parent: CFTypeRef?
        guard AXUIElementCopyAttributeValue(current, kAXParentAttribute as CFString, &parent) == .success,
              let parent, CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
        current = parent as! AXUIElement
    }
    print("No confirmed ancestor")
}
