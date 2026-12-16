import AppKit
import ApplicationServices
import DiveSkyCore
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
        let newNumbers: [String]
        var textPoint: (Int, Int)?

        var point: (Int, Int)? {
            if case .point(let x, let y) = action { return (x, y) }
            return textPoint
        }

        var label: String {
            switch action {
            case .press: "Click \(control?.name ?? "control")"
            default: action.label
            }
        }
    }

    var input = ""
    private(set) var assetStatus = ""
    private(set) var preparing = false

    func prepareSpeech() {
        guard !preparing else { return }
        preparing = true
        assetStatus = "Preparing on-device speech…"
        Task {
            defer { preparing = false }
            do {
                try await EnglishTranscription.prepareAssets()
                assetStatus = "English speech is ready on this Mac."
            } catch { assetStatus = error.localizedDescription }
        }
    }
    var locale = UserDefaults.standard.string(forKey: "speechLocale") ?? "en-US" {
        didSet { UserDefaults.standard.set(locale, forKey: "speechLocale") }
    }
    let settings = PlannerSettings()

    struct Disclosure: Identifiable {
        let id = UUID()
        let provider: String
        let contents: String
        let preview: NSImage?
    }
    private(set) var draft: Dictation?
    private var draftTarget: DesktopApp?
    private(set) var disclosure: Disclosure?
    private(set) var target: DesktopApp?

    // Explicit selection interrupts the running task. A launch completed
    // by that task updates its destination without interrupting itself.
    var selectedTarget: DesktopApp? {
        get { target }
        set { choose(newValue) }
    }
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
    @ObservationIgnored private var currentRun: Task<Void, Never>?
    @ObservationIgnored private var micTask: Task<Void, Never>?
    @ObservationIgnored private var voiceTimer: Task<Void, Never>?
    @ObservationIgnored private var spokenTurn = VoiceTurn()
    @ObservationIgnored private var voiceFinishTime: ContinuousClock.Instant?
    @ObservationIgnored private var queued: Queued?

    @ObservationIgnored private var conversation = Conversation()
    @ObservationIgnored private var recent: CommandContext?

    private struct Queued {
        var query: String
        enum DraftOperation {
            case insert(Dictation)
            case revise(Dictation, String)
        }
        var operation: DraftOperation?
        var direct: [Action]?
        var followUp = false
        var choice: Control?
        var spokenAt: ContinuousClock.Instant?
        var submitted: ContinuousClock.Instant = .now
    }
    @ObservationIgnored private let approval = ReviewGate()

    var concurrentRequests: [ModelRequest] { Array(settings.planner.activity.requests.dropLast()) }
    var thinking: ModelRequest? { settings.planner.activity.current }
    var showHUD: Bool { voiceSession || busy || thinking != nil }

    init() {
        settings.planner.activity.changed = { [weak self] in self?.sessionChanged?() }
    }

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
        draft?.pause()
        conversation = Conversation()
        recent = nil
        setStatus("")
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
            setStatus("Enable DiveSky under Screen & System Audio Recording in System Settings.")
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
                try await speech.start(locale: Locale(identifier: locale), appName: target?.name) { [weak self = self] text, error, finished in
                    self?.receiveTranscript(text, error: error, final: finished)
                }
                try Task.checkCancellation()
                listening = true
                if !busy && !isError {
                    setStatus(draft?.active == true ? "Dictating · Say Command mode to pause." : requireAddress ? "Say “\(addressWord)” before each command." : "Listening…")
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
            if now - voiceFinishTime >= .seconds(2) {
                endVoice()
                setStatus("Speech did not finalize. No action was taken. Please repeat.", error: true)
            }
            return
        }
        let activity = speech.activity
        guard listening, spokenTurn.isReady(at: now, lastSound: activity.lastSound,
            heardSpeech: activity.heardSpeech, dictating: draft?.active == true) else { return }
        voiceFinishTime = now
        if !busy { setStatus("Transcribing…") }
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
        if final && error == nil {
            submitSpokenTurn()
        } else if let error {
            endVoice()
            setStatus(error, error: true)
        }
    }

    private func submitSpokenTurn() {
        guard voiceSession else { return }
        let command = draft?.active == true ? spokenTurn.text : VoiceTurn.command(spokenTurn.text, requireAddress: requireAddress)
        let ended = speech.lastSound
        speech.cancel()
        listening = false
        spokenTurn = VoiceTurn()
        voiceFinishTime = nil
        if let command, !command.isEmpty {
            voiceAttempts += 1
            submit(command, spokenAt: ended)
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
        submit(query)
    }

    private func submit(_ query: String, spokenAt: ContinuousClock.Instant? = nil) {
        if VoiceTurn.isStop(query) { stop(); return }
        if draft?.active == true {
            if !busy { elapsed = nil; firstAction = nil }
            guard !busy else { setStatus("The editor is busy. Please repeat after it finishes.", error: true); return }
            if let result = draft?.hear(query) { handleDraft(result) }
            return
        }
        let phrase = query.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        if ["resume dictation", "continue dictation", "resume my draft", "resume draft"].contains(phrase) {
            resumeDraft()
            return
        }
        if draft != nil && ["insert draft", "insert the draft", "review draft"].contains(phrase) {
            handleDraft(.review)
            return
        }
        if ["forget that", "forget the last command", "clear context"].contains(phrase) {
            queued = nil
            currentRun?.cancel()
            respond(false)
            conversation = Conversation()
            recent = nil
            setStatus("Command context cleared.")
            return
        }
        let submitted = ContinuousClock.now
        let context = recent.flatMap { $0.valid(for: target?.id, at: submitted) ? $0 : nil }
        let route = conversation.reply(query, for: target?.id, at: submitted)
            ?? IntentRouter.route(query, bundle: target?.bundle, previous: context?.navigation, spoken: spokenAt != nil)
        switch route {
        case .stop: stop()
        case .choose(let position):
            guard let control = context?.choice(position) else {
                clarify("No current match at that position. Ask for the control by name.")
                return
            }
            enqueue(Queued(query: query, direct: [.press("#\(control.id)")], followUp: true,
                           choice: control, spokenAt: spokenAt, submitted: submitted))
        case .clarify(let message): clarify(message)
        case .direct(let actions): enqueue(Queued(query: query, direct: actions, spokenAt: spokenAt, submitted: submitted))
        case .followUp(let action): enqueue(Queued(query: query, direct: [action], followUp: true, spokenAt: spokenAt, submitted: submitted))
        case .plan: enqueue(Queued(query: query, spokenAt: spokenAt, submitted: submitted))
        }
    }

    private func clarify(_ message: String) {
        conversation = Conversation()
        recent = nil
        queued = nil
        currentRun?.cancel()
        respond(false)
        setStatus(message, error: true)
    }

    func inspect() { enqueue(Queued(query: "Show controls", direct: [.inspect])) }
    func readWindow() { enqueue(Queued(query: "Read window", direct: [.readWindow])) }

    func click(_ control: Control) {
        enqueue(Queued(query: "Click \(control.name)", direct: [.press("#\(control.id)")]))
    }

    func respond(_ allow: Bool, to requestID: UUID? = nil) {
        if let requestID, requestID != disclosure?.id && requestID != pending?.id { return }
        pending = nil
        disclosure = nil
        approval.respond(allow)
    }

    func stop() {
        draft?.pause()
        conversation = Conversation()
        recent = nil
        endVoice()
        queued = nil
        currentRun?.cancel()
        settings.cancelCheck()
        respond(false)
        setStatus(busy ? "Stopping…" : "Stopped.")
    }

    func clearActivity() {
        discardDraft()
        conversation = Conversation()
        recent = nil
        setStatus("")
        controls = []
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
        let trail = conversation
        conversation = Conversation()
        recent = nil
        let inputGuard = InputGuard()
        let origin = NSWorkspace.shared.frontmostApplication?.processIdentifier
        busy = true
        elapsed = nil
        firstAction = nil
        voiceToAction = nil
        trusted = AXIsProcessTrusted()
        screenText = nil
        setStatus(command.direct == nil ? "Checking the window…" : "Running…")
        let selected = target
        currentRun = Task { @MainActor in
            let clock = ContinuousClock()
            let startTime = command.submitted
            defer {
                respond(false)
                elapsed = Timing.milliseconds(startTime.duration(to: clock.now))
                busy = false
                currentRun = nil
                if let replacement = queued {
                    queued = nil
                    start(replacement)
                }
            }
            do {
                try inputGuard.check()
                if let operation = command.operation {
                    try await executeDraft(operation, input: inputGuard)
                } else if let actions = command.direct {
                    let preserve: Bool
                    if let selected, actions.allSatisfy({ FollowUp($0) != nil }) {
                        preserve = await desktop.hasCurrentAnchor(selected)
                    } else { preserve = false }
                    try await executeDirect(actions, command: command, selected: selected, origin: origin,
                                            startTime: startTime, inputGuard: inputGuard)
                    try Task.checkCancellation()
                    if let target, let step = recent?.navigation {
                        if command.followUp || preserve { conversation = trail }
                        conversation.record(step, for: target.id)
                    }
                } else {
                    try settings.requirePlanner()
                    guard let selected else { throw DesktopError.noTarget }
                    if settings.includeFrame && !IntentRouter.isDraft(command.query) {
                        try await AppLauncher.activate(selected, from: origin)
                    }
                    try await executePlan(command.query, on: selected, startTime: startTime, spokenAt: command.spokenAt)
                }
            } catch DesktopError.ambiguous(let matches) where command.direct?.count == 1 && matches.count <= 6 {
                guard !Task.isCancelled, let selected, target == selected else { return }
                let context = CommandContext(.choices(matches), pid: selected.id)
                guard let prompt = context.prompt else { return }
                recent = context
                append("Waiting for a choice", "\(matches.count) controls matched in \(selected.name). No click was sent.")
                setStatus(prompt)
                reveal?()
            } catch is CancellationError {
                append("Stopped", "Pending actions were cancelled.")
                setStatus("Stopped.")
            } catch {
                append("Could not complete the command", error.localizedDescription)
                setStatus(error.localizedDescription, error: true)
            }
        }
    }

    private func executeDirect(_ actions: [Action], command: Queued, selected: DesktopApp?,
                               origin: pid_t?, startTime: ContinuousClock.Instant, inputGuard: InputGuard) async throws {
        var destination = selected
        var remaining = actions[...]
        if case .open(let name) = actions.first {
            let app: DesktopApp
            do {
                app = try await AppLauncher.open(name)
            } catch DesktopError.unsupported where selected != nil && actions.count == 1 && name.contains(" ") {
                try settings.requirePlanner()
                // Requests such as “Open the email from Lia” refer to content within the target.
                guard let selected else { throw DesktopError.noTarget }
                if settings.includeFrame { try await AppLauncher.activate(selected, from: origin) }
                try await executePlan(command.query, on: selected, startTime: startTime, spokenAt: command.spokenAt)
                return
            }
            chooseAfterOpen(app)
            append("Opened \(app.name)", "Launch Services confirmed the application.")
            setStatus("Opened \(app.name).")
            markFirstAction(startTime, spokenAt: command.spokenAt)
            destination = app
            remaining.removeFirst()
        }
        var verifiedPage = false
        if case .visit(let url) = remaining.first {
            let launched = remaining.count != actions.count
            if launched {
                guard SiteNavigation.isBrowserLaunch(actions[0]), let destination,
                      AppLauncher.browsers.contains(destination.bundle) else { throw DesktopError.stale }
            }
            guard remaining.count == 1 || SiteNavigation.verifiedContinuation(Array(remaining)) else {
                throw DesktopError.stale
            }
            try inputGuard.check()
            if actions.last == .surface(.compose), draft?.text.isEmpty == false {
                throw DesktopError.unsupported("Resume the existing draft or discard it before starting a new one.")
            }
            let app = try await AppLauncher.visit(url, using: destination)
            if launched && app != destination { throw DesktopError.stale }
            chooseAfterOpen(app)
            append("Opened \(url.host ?? "website")", app.name)
            setStatus("Opened in \(app.name).")
            markFirstAction(startTime, spokenAt: command.spokenAt)
            destination = app
            remaining.removeFirst()
            if !remaining.isEmpty {
                try await desktop.waitForDestination(url, in: app, input: inputGuard)
                verifiedPage = true
            }
        }
        guard !remaining.isEmpty else { return }
        guard let app = destination else { throw DesktopError.noTarget }
        let workflow = DirectWorkflow(desktop: desktop, target: app, inputGuard: inputGuard)
        let measured = measureChanges && remaining.contains(where: \.canMeasureChange)
        let initialOrigin = remaining.count == actions.count ? origin : nil
        let observation = try await workflow.run(remaining, origin: initialOrigin, followUp: command.followUp,
                                                  verifiedPage: verifiedPage, measureSince: measured ? command.spokenAt ?? startTime : nil) {
            let status = "Search field focused."
            append("Search", status)
            setStatus(status)
        } dispatch: { action, from in
            try await execute(action, on: app, inputGuard: workflow.inputGuard, activationOrigin: from,
                              choice: command.choice, searchFocused: workflow.searchFocused)
            markFirstAction(startTime, spokenAt: command.spokenAt)
        }
        if let step = remaining.last.flatMap(FollowUp.init) {
            recent = CommandContext(.navigation(step), pid: app.id)
        }
        switch observation {
        case .changed(let delay):
            changeSamples = Array((changeSamples + [delay]).suffix(100))
            let source = command.spokenAt == nil ? "submission" : "speech"
            append("Window changed", "First observed change after \(source) · \(Int(delay.rounded())) ms")
        case .unchanged: append("No change verified", "The window stayed still or became unavailable.")
        case .disabled: break
        }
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
        let runner = PlanRunner(desktop: desktop, settings: settings)
        let result = try await runner.run(goal: goal, app: app) { snapshot in
            controls = snapshot.controls
            setStatus(settings.includeFrame && !IntentRouter.isDraft(goal) ? "Reading the screen…" : "Checking controls…")
        } disclose: { provider, contents, image in
            disclosure = Disclosure(provider: provider, contents: contents, preview: image)
            setStatus("Review data before sending.")
            reveal?()
            return try await approval.wait()
        } dispatch: { action, frame, title, inputGuard in
            try await execute(action, on: app, planGoal: goal, frame: frame, title: title, inputGuard: inputGuard)
            markFirstAction(startTime, spokenAt: spokenAt)
        }
        switch result {
        case .inserted: setStatus("Text inserted. Review it in the target app.")
        case .finished(let count):
            setStatus(count == 0 ? "The planner proposed no actions." : "The plan ended. Review the result in \(app.name).")
        case .limit: setStatus("The plan reached eight actions. Review the result before continuing.")
        case .answer(let text):
            markFirstAction(startTime, spokenAt: spokenAt)
            append("Answer", text)
            setStatus(text)
            if text.count > 55 { reveal?() }
        case .question(let text):
            setStatus(text.isEmpty ? "Try a more specific command." : text)
            reveal?()
        }
    }

    private func execute(_ action: Action, on app: DesktopApp, planGoal: String? = nil,
                         frame: WindowReader.Frame? = nil, title: String? = nil,
                         inputGuard: InputGuard, activationOrigin: pid_t? = nil, choice: Control? = nil,
                         searchFocused: ((InputGuard) -> Void)? = nil) async throws {
        let planned = planGoal != nil
        var textHit: WindowReader.TextHit?
        switch action {
        case .surface(let intent):
            guard !planned else { throw DesktopError.stale }
            setStatus("Finding \(intent.rawValue.lowercased())…")
            let workflow = SurfaceWorkflow(desktop: desktop, app: app)
            let result = try await workflow.run(intent, input: inputGuard, origin: activationOrigin,
                                                hasDraft: draft?.text.isEmpty == false) { control in
                try Task.checkCancellation()
                self.pending = Pending(action: .press(control.name), control: control, target: app,
                                       preview: nil, newNumbers: [])
                self.setStatus(intent == .compose
                    ? "This control could publish a post. Approve only if it opens an editor."
                    : "Check the control for “\(intent.rawValue)” before clicking.")
                self.reveal?()
                guard try await self.approval.wait() else { throw CancellationError() }
                let consent = InputGuard()
                let origin = NSWorkspace.shared.frontmostApplication?.processIdentifier
                try await AppLauncher.activate(app, from: origin)
                try consent.check()
                return consent
            }
            try Task.checkCancellation()
            switch result {
            case .focused(let consent):
                try consent.check()
                searchFocused?(consent)
                setStatus("Search field focused.")
            case .editor(let id):
                draft = Dictation(editor: id)
                draftTarget = app
                setStatus("Dictating · Say Command mode to pause.")
            case .mediaRequired:
                setStatus("Instagram requires a photo or video. Choose media yourself before dictating a caption.")
            case .dispatched:
                setStatus("\(intent.rawValue) · Input sent to \(app.name).")
            }
            append(intent.rawValue, app.name)
            return
        case .inspect:
            let snapshot = try await desktop.inspect(app)
            controls = snapshot.controls
            append("Inspected \(app.name)", "\(controls.count) controls · \(Int(snapshot.elapsed.rounded())) ms")
            setStatus(controls.isEmpty ? "No named controls were found in this window." : "Found \(controls.count) controls.")
            return
        case .pressText(let text):
            guard AXIsProcessTrusted() else { throw DesktopError.permission }
            let snapshot = try await desktop.inspect(app)
            try await AppLauncher.activate(app, from: activationOrigin)
            try await desktop.validateWindow(app)
            setStatus("Finding text on screen…")
            textHit = try await WindowReader.locate(text: text, app: app, title: snapshot.title)
            try inputGuard.check()
            try await desktop.validateWindow(app)
        case .readWindow:
            try await AppLauncher.activate(app, from: activationOrigin)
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

        if !planned, case .key = action, ActionReview.needsApproval(action, planned: false) {
            _ = try await desktop.inspect(app)
        }
        if case .shortcut(let shortcut) = action {
            _ = try shortcut.event(in: app.bundle)
            if !planned && shortcut.review { _ = try await desktop.inspect(app) }
        }
        var control: Control?
        if case .press(let label) = action {
            if !planned {
                let query = ControlQuery(label)
                if query.isReference {
                    guard case .found = query.resolve(among: controls) else { throw DesktopError.stale }
                } else {
                    controls = try await desktop.inspect(app).controls
                }
            }
            control = try await desktop.resolve(label, on: app, rescan: false)
        }
        let spatial: Bool
        let partialMatch: Bool
        if case .press(let label) = action, let control {
            let query = ControlQuery(label)
            spatial = query.spatial != nil
            partialMatch = query.requiresReview(control)
        } else {
            spatial = false
            partialMatch = false
        }
        var guardAtDispatch = inputGuard
        var origin = activationOrigin
        if let choice, control != choice { throw DesktopError.stale }
        if choice != nil || spatial || partialMatch || control.map(ActionReview.reviewsControl) == true || ActionReview.needsApproval(action, planned: planned) {
            let preview = (textHit?.frame ?? frame).map { NSImage(cgImage: $0.image, size: .zero) }
            let numbers: [String]
            if case .type(let text) = action, let planGoal {
                numbers = DraftReview.newNumbers(in: text, comparedWith: planGoal)
            } else {
                numbers = []
            }
            let item = Pending(action: action, control: control, target: app, preview: preview,
                               newNumbers: numbers, textPoint: textHit.map { ($0.x, $0.y) })
            if spatial { setStatus("Check the suggested neighboring control before clicking.") }
            else if partialMatch { setStatus("Only part of this label matched. Check the full name.") }
            else { setStatus("Review the proposed action.") }
            try Task.checkCancellation()
            pending = item
            reveal?()
            let allowed = try await approval.wait()
            guard allowed else { throw CancellationError() }
            guardAtDispatch = InputGuard()
            origin = NSWorkspace.shared.frontmostApplication?.processIdentifier
        }
        try Task.checkCancellation()
        if planned { setStatus("Applying approved action…") }
        try await AppLauncher.activate(app, from: origin)
        try guardAtDispatch.check()
        try await desktop.validateWindow(app)
        if case .pressText(let label) = action {
            guard let textHit else { throw DesktopError.stale }
            // The center pixels alone cannot distinguish a changed label or
            // a second match that appeared elsewhere during review.
            let fresh = try await WindowReader.locate(text: label, app: app, title: textHit.title)
            try guardAtDispatch.check()
            try await desktop.validateWindow(app)
            guard fresh.frame.windowID == textHit.frame.windowID,
                  fresh.frame.bounds == textHit.frame.bounds,
                  fresh.x == textHit.x, fresh.y == textHit.y else { throw DesktopError.stale }
            try await WindowReader.click(x: textHit.x, y: textHit.y, from: textHit.frame, app: app,
                                         title: textHit.title, inputGuard: guardAtDispatch)
        } else if case .point(let x, let y) = action {
            guard settings.includeFrame, let frame else { throw DesktopError.stale }
            try await WindowReader.click(x: x, y: y, from: frame, app: app, title: title, inputGuard: guardAtDispatch)
        } else if case .gesture(let gesture) = action {
            guard settings.includeFrame, let frame else { throw DesktopError.stale }
            try await WindowReader.perform(gesture, from: frame, app: app, title: title, inputGuard: guardAtDispatch)
        } else {
            let verifyFocus: Bool
            switch action {
            case .key, .type: verifyFocus = planned || ActionReview.needsApproval(action, planned: false)
            case .shortcut(let shortcut): verifyFocus = planned || shortcut.review
            default: verifyFocus = false
            }
            try await desktop.perform(action, control: control, on: app, revalidateFocus: verifyFocus, inputGuard: guardAtDispatch)
        }
        let name = control.map { "Clicked \($0.name)" } ?? action.label
        append(name, "Input sent to \(app.name).")
        setStatus("Action sent to \(app.name).")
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

@MainActor
extension ConsoleModel {
    func pauseDraft() {
        draft?.pause()
        setStatus("Command mode. Your draft is still in DiveSky.")
    }

    func discardDraft() {
        draft = nil
        draftTarget = nil
        setStatus("Draft cleared.")
    }

    func resumeDraft() {
        guard let draftTarget, target == draftTarget, draft != nil, !busy else {
            setStatus("Return to the original app or focus an editor and start dictation.", error: true)
            return
        }
        draft?.resume()
        setStatus("Dictating · Say Command mode to pause.")
    }

    func reviewDraft() { handleDraft(.review) }

    private func handleDraft(_ result: Dictation.Result) {
        guard let draft else { return }
        switch result {
        case .updated, .unchanged: setStatus("Dictating · \(draft.text.count) characters · Not inserted")
        case .problem(let message): setStatus(message, error: true)
        case .paused: pauseDraft()
        case .discard: discardDraft()
        case .command(let next): submit(next)
        case .review:
            guard !busy, target == draftTarget, !draft.text.isEmpty else {
                setStatus("Return to the draft’s original editor before inserting text.", error: true)
                return
            }
            self.draft?.pause()
            enqueue(Queued(query: "Insert draft", operation: .insert(draft)))
        case .revise(let instruction):
            enqueue(Queued(query: "Revise draft", operation: .revise(draft, instruction)))
        }
    }

    private func executeDraft(_ operation: Queued.DraftOperation, input: InputGuard) async throws {
        guard let target, target == draftTarget else { throw DesktopError.stale }
        switch operation {
        case .insert(let copy):
            pending = Pending(action: .type(copy.text), control: nil, target: target, preview: nil, newNumbers: [])
            setStatus("Review this draft. Check the destination before insertion.")
            reveal?()
            guard try await approval.wait() else { throw CancellationError() }
            let guardAtReview = InputGuard()
            let origin = NSWorkspace.shared.frontmostApplication?.processIdentifier
            try await AppLauncher.activate(target, from: origin)
            guard draft?.editor == copy.editor, draft?.text == copy.text else { throw DesktopError.stale }
            try await desktop.insertDraft(copy.text, id: copy.editor, target: target, input: guardAtReview)
            discardDraft()
            setStatus("Draft text detected in the editor.")
        case .revise(let copy, let instruction):
            let editor = DraftRevision(settings: settings)
            let text = try await editor.revise(copy, instruction: instruction, appName: target.name)
            try input.check()
            guard draft == copy else { throw DesktopError.stale }
            draft?.change(to: text, revision: true)
            setStatus("Draft revised locally. Say Undo that to restore the previous version.")
        }
    }
}
