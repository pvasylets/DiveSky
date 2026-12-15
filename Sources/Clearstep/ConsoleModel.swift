import AppKit
import ApplicationServices
import ClearstepCore
import Foundation
import Observation

@MainActor @Observable
final class ConsoleModel {
    struct Record: Identifiable {
        let id = UUID()
        let label: String
        let detail: String
    }

    struct Pending: Identifiable {
        let id = UUID()
        let action: Action
        let control: Control?
        let target: DesktopApp
        let preview: NSImage?

        var label: String {
            switch action {
            case .press: "Click \(control?.name ?? "control")"
            default: action.label
            }
        }
    }

    var input = ""
    var allowVision = UserDefaults.standard.bool(forKey: "allowVision") {
        didSet { UserDefaults.standard.set(allowVision, forKey: "allowVision") }
    }
    var locale = UserDefaults.standard.string(forKey: "speechLocale") ?? "en-US" {
        didSet { UserDefaults.standard.set(locale, forKey: "speechLocale") }
    }
    var plannerBackend = PlannerBackend(rawValue: UserDefaults.standard.string(forKey: "planner") ?? "") ?? .apple {
        didSet { UserDefaults.standard.set(plannerBackend.rawValue, forKey: "planner") }
    }
    var ollamaModel = UserDefaults.standard.string(forKey: "ollamaModel") ?? "qwen3:4b" {
        didSet { UserDefaults.standard.set(ollamaModel, forKey: "ollamaModel") }
    }
    var openAIModel = "gpt-4.1-mini"
    var anthropicModel = "claude-sonnet-4-6"
    var openAIKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"] ?? ""
    var anthropicKey = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"] ?? ""
    var shareRemoteImage = false
    var includeFrame: Bool { plannerBackend.isRemote ? shareRemoteImage : plannerBackend == .ollama && allowVision }
    var providerModel: String {
        switch plannerBackend {
        case .openAI: openAIModel
        case .anthropic: anthropicModel
        default: ollamaModel
        }
    }
    var providerKey: String {
        switch plannerBackend {
        case .openAI: openAIKey
        case .anthropic: anthropicKey
        default: ""
        }
    }
    var connectionStatus = ""
    var checking = false

    func checkConnection() {
        let backend = plannerBackend
        let model = providerModel
        let key = providerKey
        checking = true
        connectionStatus = "Checking with a synthetic example…"
        Task {
            defer { checking = false }
            do {
                let step = try await planner.next(goal: "Click the Blue button.", app: "Color chooser",
                    controls: [Control(id: 1, role: "AXButton", name: "Green"), Control(id: 2, role: "AXButton", name: "Blue")],
                    steps: [], backend: backend, ollamaModel: model, image: nil, apiKey: key)
                if case .action(.press("#2")) = step { connectionStatus = "Connected · test passed" }
                else { connectionStatus = "Connected. The model missed the test target." }
            } catch { connectionStatus = error.localizedDescription }
        }
    }

    struct Disclosure: Identifiable {
        let id = UUID()
        let provider: String
        let contents: String
        let preview: NSImage?
    }
    private(set) var disclosure: Disclosure?
    var target: DesktopApp?
    var apps: [DesktopApp] = []
    private(set) var levels = [Float](repeating: 0, count: 15)
    private(set) var listening = false
    private(set) var voiceSession = false {
        didSet { sessionChanged?() }
    }
    private(set) var transcript = ""
    private(set) var voiceToAction: Double?
    private(set) var voiceSamples: [Double] = []
    private(set) var voiceAttempts = 0
    var measureChanges = false
    var requireAddress = true
    var addressWord: String {
        if locale.hasPrefix("ru") { return "Компьютер" }
        if locale.hasPrefix("pl") { return "Komputer" }
        return "Computer"
    }
    private(set) var changeSamples: [Double] = []
    private(set) var busy = false {
        didSet { sessionChanged?() }
    }
    private(set) var trusted = AXIsProcessTrusted()
    private(set) var status = ""
    private(set) var isError = false
    private(set) var controls: [Control] = []
    private(set) var screenText: String?
    private(set) var records: [Record] = []
    private(set) var pending: Pending?
    private(set) var elapsed: Double?
    private(set) var firstAction: Double?
    var reveal: (() -> Void)?
    @ObservationIgnored var sessionChanged: (() -> Void)?

    @ObservationIgnored private let desktop = Desktop()
    @ObservationIgnored private let speech = SpeechInput()
    @ObservationIgnored private let planner = LocalPlanner()
    @ObservationIgnored private var currentRun: Task<Void, Never>?
    @ObservationIgnored private var micTask: Task<Void, Never>?
    @ObservationIgnored private var voiceTimer: Task<Void, Never>?
    @ObservationIgnored private var spokenTurn = VoiceTurn()
    @ObservationIgnored private var voiceFinishTime: ContinuousClock.Instant?
    @ObservationIgnored private var queued: Queued?

    private struct Queued {
        var query: String
        var direct: [Action]?
        var spokenAt: ContinuousClock.Instant?
    }
    @ObservationIgnored private var approval: CheckedContinuation<Bool, Never>?

    var modelAvailable: Bool { planner.available }
    var showHUD: Bool { voiceSession || busy }

    func refresh() {
        let own = ProcessInfo.processInfo.processIdentifier
        apps = NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, app.processIdentifier != own else { return nil }
            return DesktopApp(app)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        trusted = AXIsProcessTrusted()
    }

    func choose(_ candidate: DesktopApp?) {
        guard candidate != target else { return }
        if busy || voiceSession { stop() }
        target = candidate
        controls = []
        screenText = nil
    }

    func chooseFrontmost(_ application: NSRunningApplication?, replace: Bool = false) {
        refresh()
        guard (replace || target == nil), let application, let candidate = DesktopApp(application),
              apps.contains(candidate) else { return }
        choose(candidate)
    }

    func requestAccessibility() {
        trusted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        setStatus(trusted ? "Accessibility is ready." : "After granting access, return here and run the command again.")
    }

    func requestCapture() {
        if CGRequestScreenCaptureAccess() {
            setStatus("Screen Recording is ready.")
        } else {
            setStatus("Enable Clearstep under Screen & System Audio Recording in System Settings.")
        }
    }

    func toggleSpeech() {
        if voiceSession { endVoice(); return }
        guard !busy else { return }
        voiceSession = true
        transcript = ""
        setStatus("Starting the microphone…")
        listen()
        voiceTimer = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(45)) } catch { return }
                self?.advanceVoice()
            }
        }
    }

    private func listen() {
        guard voiceSession, micTask == nil else { return }
        spokenTurn = VoiceTurn()
        voiceFinishTime = nil
        micTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { micTask = nil }
            do {
                try await speech.start(locale: Locale(identifier: locale)) { [weak self = self] text, error, finished in
                    self?.receiveTranscript(text, error: error, final: finished)
                }
                try Task.checkCancellation()
                listening = true
                if !busy && !isError {
                    setStatus(requireAddress ? "Say “\(addressWord)” before each command." : "Listening…")
                }
            } catch is CancellationError {
                return
            } catch {
                endVoice()
                setStatus(error.localizedDescription, error: true)
            }
        }
    }

    private func advanceVoice() {
        guard voiceSession else { return }
        let level = speech.takePeak()
        if level > 0 || levels.contains(where: { $0 > 0 }) {
            levels = Array(levels.dropFirst()) + [level]
        }
        let now = ContinuousClock().now
        if let voiceFinishTime {
            if now - voiceFinishTime >= .milliseconds(180) { submitSpokenTurn() }
            return
        }
        guard listening, spokenTurn.isReady(at: now, lastSound: speech.lastSound) else { return }
        if let phrase = VoiceTurn.command(spokenTurn.text, requireAddress: requireAddress),
           CommandParser.spokenDirections(phrase) != nil {
            submitSpokenTurn()
            return
        }
        voiceFinishTime = now
        speech.finish()
    }

    private func receiveTranscript(_ text: String?, error: String?, final: Bool) {
        guard voiceSession else { return }
        if let text {
            if spokenTurn.text.isEmpty && !busy { setStatus("Listening…") }
            transcript = text
            spokenTurn.update(text, at: ContinuousClock().now)
            if let phrase = VoiceTurn.command(text, requireAddress: requireAddress), VoiceTurn.isStop(phrase) {
                stop()
                return
            }
        }
        if final || (error != nil && !spokenTurn.text.isEmpty && voiceFinishTime != nil) {
            submitSpokenTurn()
        } else if let error, text == nil {
            endVoice()
            setStatus(error, error: true)
        }
    }

    private func submitSpokenTurn() {
        guard voiceSession else { return }
        let command = VoiceTurn.command(spokenTurn.text, requireAddress: requireAddress)
        let ended = speech.lastSound
        speech.cancel()
        listening = false
        spokenTurn = VoiceTurn()
        voiceFinishTime = nil
        if let command {
            voiceAttempts += 1
            let direct = CommandParser.actions(command, spoken: true)
            enqueue(Queued(query: command, direct: direct, spokenAt: ended))
        }
        listen()
    }

    private func endVoice() {
        voiceSession = false
        levels = Array(repeating: 0, count: levels.count)
        _ = speech.takePeak()
        listening = false
        voiceTimer?.cancel()
        voiceTimer = nil
        micTask?.cancel()
        speech.cancel()
        spokenTurn = VoiceTurn()
        voiceFinishTime = nil
        if !busy { setStatus("Microphone off.") }
    }

    func run() {
        guard let query = sanitizedInput() else { return }
        if VoiceTurn.isStop(query) { stop(); return }
        let direct = CommandParser.actions(query)
        enqueue(Queued(query: query, direct: direct))
    }

    func inspect() { enqueue(Queued(query: "Show controls", direct: [.inspect])) }
    func readWindow() { enqueue(Queued(query: "Read window", direct: [.readWindow])) }

    func click(_ control: Control) {
        enqueue(Queued(query: "Click \(control.name)", direct: [.press("#\(control.id)")]))
    }

    func respond(_ allow: Bool) {
        let continuation = approval
        approval = nil
        pending = nil
        disclosure = nil
        continuation?.resume(returning: allow)
    }

    func stop() {
        endVoice()
        queued = nil
        currentRun?.cancel()
        respond(false)
        setStatus(busy ? "Stopping…" : "Stopped.")
    }

    func clearActivity() {
        records = []
        transcript = ""
        voiceSamples = []
        voiceAttempts = 0
        changeSamples = []
        screenText = nil
        elapsed = nil
        firstAction = nil
        voiceToAction = nil
    }

    private func sanitizedInput() -> String? {
        let command = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty else { return nil }
        guard command.count <= CommandParser.maxInputLength else {
            setStatus("Use a command shorter than 4001 characters.", error: true)
            return nil
        }
        return command
    }

    private func enqueue(_ command: Queued) {
        guard currentRun != nil else { start(command); return }
        queued = command
        currentRun?.cancel()
        respond(false)
        setStatus("Switching commands…")
    }

    private func start(_ command: Queued) {
        let origin = NSWorkspace.shared.frontmostApplication?.processIdentifier
        busy = true
        elapsed = nil
        firstAction = nil
        voiceToAction = nil
        trusted = AXIsProcessTrusted()
        screenText = nil
        setStatus("Running…")
        let selected = target
        currentRun = Task { @MainActor in
            let clock = ContinuousClock()
            let startTime = clock.now
            defer {
                elapsed = Timing.milliseconds(startTime.duration(to: clock.now))
                busy = false
                currentRun = nil
                if let replacement = queued {
                    queued = nil
                    start(replacement)
                }
            }
            do {
                if let actions = command.direct {
                    var destination = selected
                    var remaining = actions[...]
                    if case .open(let name) = actions.first {
                        let app: DesktopApp
                        do {
                            app = try await open(name)
                        } catch DesktopError.unsupported where selected != nil && actions.count == 1 && name.contains(" ") {
                            // Requests such as “Open the email from Lia” refer to content within the target.
                            guard let selected else { throw DesktopError.noTarget }
                            if includeFrame { try await activate(selected, from: origin) }
                            try await executePlan(command.query, on: selected, startTime: startTime, spokenAt: command.spokenAt)
                            return
                        }
                        chooseAfterOpen(app)
                        append("Opened \(app.name)", "Launch Services confirmed the application.")
                        setStatus("Opened \(app.name).")
                        markFirstAction(startTime, spokenAt: command.spokenAt)
                        destination = app
                        remaining.removeFirst()
                    } else if case .visit(let url) = actions.first {
                        let app = try await visit(url, using: selected)
                        chooseAfterOpen(app)
                        append("Opened \(url.host ?? "website")", app.name)
                        setStatus("Opened in \(app.name).")
                        markFirstAction(startTime, spokenAt: command.spokenAt)
                        destination = app
                        remaining.removeFirst()
                    }
                    guard !remaining.isEmpty else { return }
                    guard let selected = destination else { throw DesktopError.noTarget }
                    let physicalInput = desktopInputStamp()
                    let scroll = remaining.contains { if case .scroll = $0 { return true }; return false }
                    let measuring = measureChanges && (scroll || CommandParser.spokenDirections(command.query) != nil)
                    let baseline: WindowReader.Frame?
                    if measuring {
                        try await activate(selected, from: origin)
                        let title = try await desktop.windowTitle(selected)
                        baseline = try await WindowReader.capture(app: selected, title: title)
                        guard desktopInputStamp() <= physicalInput + 0.025 else { throw DesktopError.intervened }
                    } else { baseline = nil }
                    var probe: Task<Double?, Never>?
                    defer { probe?.cancel() }
                    try await DirectSequence.send(remaining, stillInControl: {
                        desktopInputStamp() <= physicalInput + 0.025
                    }) { index, action in
                        try await execute(action, on: selected, planned: false,
                                          activationOrigin: index == 0 && remaining.count == actions.count ? origin : nil)
                        markFirstAction(startTime, spokenAt: command.spokenAt)
                        if let baseline, index == 0 {
                            let ended = command.spokenAt ?? startTime
                            probe = Task {
                                await WindowReader.changeDelay(from: baseline, app: selected, since: ended)
                            }
                        }
                    }
                    if let probe {
                        let delay = await probe.value
                        try Task.checkCancellation()
                        if let delay {
                            changeSamples = Array((changeSamples + [delay]).suffix(100))
                            let source = command.spokenAt == nil ? "submission" : "speech"
                            append("Window changed", "First observed change after \(source) · \(Int(delay.rounded())) ms")
                        } else {
                            append("No change verified", "The window stayed still or became unavailable.")
                        }
                    }
                } else {
                    guard let selected else { throw DesktopError.noTarget }
                    if includeFrame {
                        try await activate(selected, from: origin)
                    }
                    try await executePlan(command.query, on: selected, startTime: startTime, spokenAt: command.spokenAt)
                }
            } catch is CancellationError {
                append("Stopped", "Pending actions were cancelled.")
                setStatus("Stopped.")
            } catch {
                append("Could not complete the command", error.localizedDescription)
                setStatus(error.localizedDescription, error: true)
            }
        }
    }

    private func desktopInputStamp() -> TimeInterval {
        let types: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel]
        let newest = types.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }
            .min() ?? 0
        return ProcessInfo.processInfo.systemUptime - newest
    }

    private func markFirstAction(_ start: ContinuousClock.Instant, spokenAt: ContinuousClock.Instant?) {
        guard firstAction == nil else { return }
        let now = ContinuousClock().now
        firstAction = Timing.milliseconds(now - start)
        if let spokenAt {
            let sample = Timing.milliseconds(now - spokenAt)
            voiceToAction = sample
            voiceSamples = Array((voiceSamples + [sample]).suffix(100))
        }
    }

    private func executePlan(_ goal: String, on app: DesktopApp, startTime: ContinuousClock.Instant,
                             spokenAt: ContinuousClock.Instant?) async throws {
        let backend = plannerBackend
        guard backend != .apple || modelAvailable else {
            throw DesktopError.unsupported("Couldn’t match a direct command. Try “show controls” or select Ollama in Settings.")
        }
        let model = providerModel
        let key = providerKey
        if backend.isRemote && key.isEmpty { throw DesktopError.unsupported("Enter an API key in Settings.") }
        let usesImages = includeFrame
        var sent: [String] = []
        for _ in 0..<8 {
            guard backend == plannerBackend else { throw CancellationError() }
            try Task.checkCancellation()
            let snapshot = try await desktop.inspect(app)
            controls = snapshot.controls
            setStatus("Planning the next action…")
            let frame = usesImages && includeFrame
                ? try await WindowReader.capture(app: app, title: snapshot.title) : nil
            let image = frame?.jpeg
            if frame != nil && image == nil {
                throw DesktopError.unsupported("Could not encode the selected window. No request was sent.")
            }
            let observedControls = snapshot.controls
            if backend.isRemote {
                let labels = observedControls.filter(\.enabled).prefix(CommandParser.readOnly(goal) && frame != nil ? 0 : 72).map { "#\($0.id) \($0.role) · \($0.name)" }
                disclosure = Disclosure(provider: backend.rawValue,
                    contents: ([goal, app.name] + Array(sent.suffix(4)) + labels).joined(separator: "\n"),
                    preview: frame.map { NSImage(cgImage: $0.image, size: .zero) })
                setStatus("Review data before sending.")
                reveal?()
                let allowed = await withCheckedContinuation { approval = $0 }
                guard allowed, plannerBackend == backend, image == nil || includeFrame else { throw CancellationError() }
                try Task.checkCancellation()
            }
            let lastInput = desktopInputStamp()
            switch try await planner.next(goal: goal, app: app.name, controls: observedControls, steps: sent,
                                          backend: backend, ollamaModel: model, image: image, apiKey: key) {
            case .action(let action):
                guard !CommandParser.readOnly(goal) else {
                    throw DesktopError.unsupported("The model proposed an action for a question. No input was sent.")
                }
                guard desktopInputStamp() <= lastInput + 0.025 else { throw DesktopError.intervened }
                let description: String
                if case .press(let selector) = action {
                    description = try await desktop.resolve(selector, on: app, rescan: false).name
                } else {
                    description = action.label
                }
                guard sent.last != description else {
                    throw DesktopError.unsupported("The planner repeated an action. Inspect the result before continuing.")
                }
                try await execute(action, on: app, planned: true, frame: frame, title: snapshot.title)
                markFirstAction(startTime, spokenAt: spokenAt)
                sent.append(description)
                if case .type = action {
                    setStatus("Text inserted. Review it in the target app.")
                    return
                }
                // Let the target publish its next UI state before taking a new observation.
                try await Task.sleep(for: .milliseconds(90))
            case .finished:
                setStatus(sent.isEmpty ? "The planner proposed no actions." : "The plan ended. Review the result in \(app.name).")
                return
            case .answer(let text):
                markFirstAction(startTime, spokenAt: spokenAt)
                append("Answer", text)
                setStatus(text)
                if text.count > 55 { reveal?() }
                return
            case .question(let text):
                setStatus(text.isEmpty ? "Try a more specific command." : text)
                reveal?()
                return
            }
        }
        setStatus("The plan reached eight actions. Review the result before continuing.")
    }

    private func execute(_ action: Action, on app: DesktopApp, planned: Bool,
                         frame: WindowReader.Frame? = nil, title: String? = nil,
                         activationOrigin: pid_t? = nil) async throws {
        switch action {
        case .inspect:
            let snapshot = try await desktop.inspect(app)
            controls = snapshot.controls
            append("Inspected \(app.name)", "\(controls.count) controls · \(Int(snapshot.elapsed.rounded())) ms")
            setStatus(controls.isEmpty ? "No named controls were found in this window." : "Found \(controls.count) controls.")
            return
        case .pressText(let text):
            guard AXIsProcessTrusted() else { throw DesktopError.permission }
            let snapshot = try await desktop.inspect(app)
            try await activate(app, from: activationOrigin)
            try await WindowReader.click(text: text, app: app, title: snapshot.title)
            append("Clicked text \(text)", "Matched one visible text region in \(app.name).")
            setStatus("Action sent to \(app.name).")
            return
        case .readWindow:
            try await activate(app, from: activationOrigin)
            let title = try? await desktop.windowTitle(app)
            try Task.checkCancellation()
            let text = try await WindowReader.read(app: app, title: title)
            try Task.checkCancellation()
            screenText = text
            let count = screenText?.count ?? 0
            append("Read \(app.name) window", "\(count) characters recognized on this Mac.")
            setStatus(count == 0 ? "No readable text was found." : "Window text is available in Controls.")
            return
        default: break
        }

        var control: Control?
        if case .press(let label) = action {
            if !planned, !label.hasPrefix("#") { controls = try await desktop.inspect(app).controls }
            control = try await desktop.resolve(label, on: app, rescan: false)
        }
        var origin = activationOrigin
        if ActionReview.needsApproval(action, planned: planned) {
            let preview = frame.map { NSImage(cgImage: $0.image, size: .zero) }
            let item = Pending(action: action, control: control, target: app, preview: preview)
            setStatus("Review the proposed action.")
            pending = item
            reveal?()
            let allowed = await withCheckedContinuation { approval = $0 }
            guard allowed else { throw CancellationError() }
            origin = NSWorkspace.shared.frontmostApplication?.processIdentifier
        }
        try Task.checkCancellation()
        try await activate(app, from: origin)
        if case .point(let x, let y) = action {
            guard includeFrame, let frame else { throw DesktopError.stale }
            try await WindowReader.click(x: x, y: y, from: frame, app: app, title: title)
        } else if case .gesture(let gesture) = action {
            guard includeFrame, let frame else { throw DesktopError.stale }
            try await WindowReader.perform(gesture, from: frame, app: app, title: title)
        } else {
            let verifyFocus: Bool
            switch action {
            case .key, .type: verifyFocus = planned
            default: verifyFocus = false
            }
            try await desktop.perform(action, control: control, on: app, revalidateFocus: verifyFocus)
        }
        let name = control.map { "Clicked \($0.name)" } ?? action.label
        append(name, "Input sent to \(app.name).")
        setStatus("Action sent to \(app.name).")
    }

    private func activate(_ app: DesktopApp, from origin: pid_t?) async throws {
        guard let instance = NSRunningApplication(processIdentifier: app.id), !instance.isTerminated else {
            throw DesktopError.closed
        }
        let foreground = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if foreground == app.id { return }
        let console = ProcessInfo.processInfo.processIdentifier
        guard foreground == console || (origin != nil && foreground == origin) else {
            throw DesktopError.foreground
        }
        if foreground == console { NSApp.yieldActivation(to: instance) }
        guard instance.activate(options: []) else { throw DesktopError.foreground }
        for _ in 0..<30 {
            try Task.checkCancellation()
            let current = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if current == app.id { return }
            if current != foreground { throw DesktopError.foreground }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw DesktopError.foreground
    }

    private func open(_ name: String) async throws -> DesktopApp {
        let supported = [
            "finder": "com.apple.finder", "textedit": "com.apple.TextEdit", "text edit": "com.apple.TextEdit",
            "preview": "com.apple.Preview", "calculator": "com.apple.calculator",
            "safari": "com.apple.Safari", "notes": "com.apple.Notes",
            "calendar": "com.apple.iCal", "mail": "com.apple.mail", "maps": "com.apple.Maps",
            "календарь": "com.apple.iCal", "почта": "com.apple.mail", "карты": "com.apple.Maps", "reminders": "com.apple.reminders",
            "music": "com.apple.Music", "google chrome": "com.google.Chrome",
            "калькулятор": "com.apple.calculator", "сафари": "com.apple.Safari",
            "файндер": "com.apple.finder", "хром": "com.google.Chrome",
        ]
        let normalized = ControlMatcher.normalize(name)
        refresh()
        let matching = apps.filter { ControlMatcher.normalize($0.name) == normalized }
        let bundle = matching.count == 1 ? matching.first?.bundle : supported[normalized]
        guard let bundle, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else {
            throw DesktopError.unsupported("Could not identify “\(name)”. Launch it in Finder or choose a running app.")
        }
        try Task.checkCancellation()
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        let instance = try await NSWorkspace.shared.openApplication(at: url, configuration: options)
        try Task.checkCancellation()
        guard let app = DesktopApp(instance) else { throw DesktopError.closed }
        return app
    }

    private func visit(_ address: URL, using selection: DesktopApp?) async throws -> DesktopApp {
        let browsers: Set<String> = ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox",
                                     "com.operasoftware.OperaAir", "com.microsoft.edgemac", "com.brave.Browser",
                                     "company.thebrowser.Browser", "com.operasoftware.Opera"]
        let chosenBrowser = selection.flatMap { browsers.contains($0.bundle) ? $0.bundle : nil }
        let destination = chosenBrowser.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            ?? NSWorkspace.shared.urlForApplication(toOpen: address)
        guard let destination else { throw DesktopError.unsupported("No browser is registered for this address.") }
        try Task.checkCancellation()
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        let instance = try await NSWorkspace.shared.open([address], withApplicationAt: destination, configuration: options)
        try Task.checkCancellation()
        guard let browser = DesktopApp(instance) else { throw DesktopError.closed }
        return browser
    }

    private func chooseAfterOpen(_ app: DesktopApp) {
        refresh()
        target = app
        controls = []
        screenText = nil
    }

    private func setStatus(_ text: String, error: Bool = false) {
        status = text
        isError = error
    }

    private func append(_ label: String, _ detail: String) {
        records.insert(Record(label: label, detail: detail), at: 0)
        if records.count > 40 { records.removeLast() }
    }
}
