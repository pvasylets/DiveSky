import AppKit
import DiveSkyCore
import SwiftUI

struct ConsoleWindow: View {
    enum Page: String, CaseIterable {
        case activity = "Activity"
        case controls = "Controls"
    }

    @Environment(\.openWindow) private var openWindow
    @Bindable var model: ConsoleModel
    let hotKey: GlobalHotKey
    let hud: SessionHUD
    @State private var page: Page = .activity
    @State private var showSettings = false
    @FocusState private var commandFocused: Bool
    private let accent = Color(red: 0.80, green: 0.69, blue: 0.49)
    private let actionTint = Color(red: 0.53, green: 0.36, blue: 0.10)

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    composer
                    if let request = model.disclosure {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Share with \(request.provider)?").font(.headline)
                            Text("This request includes your command, recent actions and the control labels below. API charges may apply.")
                                .font(.subheadline)
                            ScrollView { Text(request.contents).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                                .frame(height: 110)
                            if let image = request.preview {
                                Text("The entire window image will also be sent.").bold()
                                Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 180)
                            }
                            HStack {
                                Button("Cancel") { model.respond(false, to: request.id) }
                                Spacer()
                                Button("Send once") { model.respond(true, to: request.id) }.buttonStyle(.glassProminent).tint(actionTint)
                            }
                        }.padding(14).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                    if let pending = model.pending { review(pending) }
                    else if let draft = model.draft { draftPanel(draft) }
                    if !model.transcript.isEmpty {
                        Label(model.transcript, systemImage: "waveform")
                            .font(.subheadline)
                            .lineLimit(3)
                            .textSelection(.enabled)
                    }
                    if let request = model.thinking { ThinkingIndicator(request: request, concurrent: model.concurrentRequests) }
                    else if !model.status.isEmpty { status }
                    results
                }
                .padding(22)
                .frame(maxWidth: 850)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(minWidth: 420, minHeight: 450)
        .background {
            LinearGradient(colors: [accent.opacity(0.20), Color(nsColor: .windowBackgroundColor)],
                           startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showSettings) { settings }
        .onAppear(perform: connect)
        .onExitCommand {
            if model.showHUD || model.settings.checking { model.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh()
        }
        .onChange(of: model.pending?.id) { _, value in
            if value != nil { commandFocused = false }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 50, height: 50)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("DiveSky").font(.title2.bold())
                Text("Voice control for your Mac").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button {
                showSettings = true
            } label: {
                Label("Settings", systemImage: "gearshape").labelStyle(.iconOnly)
            }
            .buttonStyle(.glass)
            .disabled(model.busy)
            .help("Permissions, microphone language, and models")
        }
        .padding(.horizontal, 22)
        .padding(.top, 32)
        .padding(.bottom, 14)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Label("Target app", systemImage: "macwindow").font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                Picker("Target app", selection: $model.selectedTarget) {
                    Text("Choose an app").tag(DesktopApp?.none)
                    if let app = model.target, !model.apps.contains(app) {
                        Text("\(app.name) (closed)").tag(Optional(app))
                    }
                    ForEach(model.apps) { app in
                        Text(app.name).tag(Optional(app))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 190)
                .disabled(model.busy)
                Button(action: model.refresh) {
                    Label("Refresh apps", systemImage: "arrow.clockwise").labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("Refresh running applications")
            }
            TextField("Open Calculator, click Save, or type a command", text: $model.input, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .lineLimit(2...5)
                .padding(12)
                .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 9))
                .overlay {
                    RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.09))
                }
                .accessibilityLabel("Command")
                .focused($commandFocused)
            HStack(spacing: 8) {
                Button(action: model.toggleSpeech) {
                    Label(model.voiceSession ? "Mute" : "Speak",
                          systemImage: model.voiceSession ? "mic.slash" : "mic")
                }
                .buttonStyle(.glass)
                .help("Run spoken commands after a pause")
                .tint(model.voiceSession ? .red : nil)
                .disabled(model.busy && !model.voiceSession)
                Spacer(minLength: 2)
                if model.busy || model.settings.checking {
                    Button(action: model.stop) { Label("Stop", systemImage: "stop.fill") }
                        .buttonStyle(.glass)
                }
                Button(action: model.run) {
                    Label(model.busy ? "Steer" : "Run", systemImage: "arrow.right")
                }
                .buttonStyle(.glassProminent)
                .tint(actionTint)
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(model.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private var status: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: model.isError ? "exclamationmark.circle" : "circle.fill")
                .font(.system(size: model.isError ? 13 : 7, weight: .semibold))
                .foregroundStyle(model.isError ? Color.red : accent)
                .accessibilityHidden(true)
            Text(model.status)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let elapsed = model.elapsed {
                Text(elapsed < 1000 ? "\(Int(elapsed.rounded())) ms" : "\((elapsed / 1000).formatted(.number.precision(.fractionLength(2)))) s")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .accessibilityLabel("Command duration")
            }
        }
        .padding(.horizontal, 3)
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Results", selection: $page) {
                    ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 185)
                Spacer()
                if page == .controls, model.target != nil {
                    Button("Inspect") { model.inspect() }.disabled(model.busy)
                    Menu {
                        Button("Read window text", action: model.readWindow).disabled(model.busy)
                    } label: {
                        Label("Window actions", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                } else if page == .activity, !model.records.isEmpty {
                    Button("Clear", action: model.clearActivity).disabled(model.busy)
                }
            }
            switch page {
            case .activity:
                if model.records.isEmpty {
                    empty("Try a command",
                          description: "Open Calculator, or choose an app to see its available controls.",
                          icon: "command")
                    Button("Use “Open Calculator”") {
                        model.input = "Open Calculator"
                        commandFocused = true
                    }
                    .buttonStyle(.glass)
                } else {
                    if let firstAction = model.firstAction {
                        Text(model.voiceToAction.map { "End of speech to first result · \(Int($0.rounded())) ms" }
                             ?? "First result in \(Int(firstAction.rounded())) ms")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if model.voiceAttempts > 0 {
                        Text("\(model.voiceSamples.count) timed results from \(model.voiceAttempts) voice commands")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if !model.changeSamples.isEmpty,
                       let median = Timing.percentile(0.5, model.changeSamples),
                       let p95 = Timing.percentile(0.95, model.changeSamples) {
                        Text("\(model.changeSamples.count) window changes · median \(Int(median.rounded())) ms · p95 \(Int(p95.rounded())) ms")
                            .font(.caption.monospacedDigit())
                    }
                    if model.voiceSamples.count > 1,
                       let median = Timing.percentile(0.5, model.voiceSamples),
                       let p95 = Timing.percentile(0.95, model.voiceSamples) {
                        Text("First result · median \(Int(median.rounded())) ms · p95 \(Int(p95.rounded())) ms")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    VStack(spacing: 0) {
                        ForEach(model.records) { record in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(record.label).font(.subheadline.weight(.semibold))
                                Text(record.detail).font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                            Divider()
                        }
                    }
                }
            case .controls:
                if let text = model.screenText {
                    Text(text.isEmpty ? "No window text recognized." : text)
                        .textSelection(.enabled)
                        .padding(.vertical, 7)
                }
                if model.controls.isEmpty && model.screenText == nil {
                    empty("No controls to show",
                          description: model.target == nil ? "Choose an app first." : "Select Inspect to list the controls in the current window.",
                          icon: "macwindow.on.rectangle")
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.controls) { control in
                            Button { model.click(control) } label: {
                                HStack {
                                    Text(control.name)
                                    Spacer()
                                    Text("#\(control.id)").monospacedDigit().foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(model.busy || !control.enabled)
                            .help("Click \(control.name) in \(model.target?.name ?? "the target app")")
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func empty(_ title: String, description: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 19)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(description).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 7)
    }

    private func draftPanel(_ draft: Dictation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(draft.active ? "Dictation" : "Paused draft", systemImage: "square.and.pencil").font(.headline)
                Spacer()
                Text("In DiveSky only").font(.caption).foregroundStyle(.secondary)
            }
            if draft.text.isEmpty {
                Text("Dictate your text. Say “New paragraph” or “Command mode”.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ScrollView { Text(draft.text).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
                    .frame(maxHeight: 125)
            }
            HStack {
                Button(draft.active ? "Pause" : "Resume") {
                    if draft.active { model.pauseDraft() } else { model.resumeDraft() }
                }
                Button("Discard", role: .destructive, action: model.discardDraft)
                Spacer()
                Button("Review insertion", action: model.reviewDraft)
                    .disabled(draft.text.isEmpty)
            }.disabled(model.busy)
        }
        .padding(14).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func review(_ item: ConsoleModel.Pending) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(item.label, systemImage: "hand.raised").font(.headline)
            Text(item.target.name).font(.subheadline).foregroundStyle(.secondary)
            if let (x, y) = item.point, let image = item.preview {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .overlay {
                        GeometryReader { geometry in
                            Circle().strokeBorder(.yellow, lineWidth: 3)
                                .frame(width: 19, height: 19)
                                .position(x: geometry.size.width * CGFloat(x) / 1000,
                                          y: geometry.size.height * CGFloat(y) / 1000)
                        }
                    }
                    .frame(maxHeight: 160)
                    .accessibilityLabel("Window preview with the proposed click position")
            }
            if case .gesture(let gesture) = item.action, let image = item.preview {
                Image(nsImage: image).resizable().scaledToFit().overlay {
                    GeometryReader { geo in
                        let start = CGPoint(x: CGFloat(gesture.x) * geo.size.width / 1000, y: CGFloat(gesture.y) * geo.size.height / 1000)
                        let end = CGPoint(x: CGFloat(gesture.endX) * geo.size.width / 1000, y: CGFloat(gesture.endY) * geo.size.height / 1000)
                        Path { path in path.move(to: start); path.addLine(to: end) }.stroke(.yellow, lineWidth: 3)
                        Circle().fill(.yellow).frame(width: 11, height: 11).position(start)
                        Circle().strokeBorder(.yellow, lineWidth: 2).frame(width: 17, height: 17).position(end)
                    }
                }.frame(maxHeight: 200)
            }
            if case .type(let text) = item.action {
                if !item.newNumbers.isEmpty {
                    let sample = item.newNumbers.prefix(3).map { value in
                        value.count > 20 ? String(value.prefix(20)) + "…" : value
                    }.joined(separator: ", ")
                    let suffix = item.newNumbers.count > 3 ? " and other figures" : ""
                    Label("Check \(sample)\(suffix) against your request.", systemImage: "exclamationmark.triangle")
                        .font(.subheadline.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
                ScrollView {
                    Text(text).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 100)
            }
            HStack {
                Button("Stop", role: .cancel) { model.respond(false, to: item.id) }
                Spacer()
                Button("Allow once") { model.respond(true, to: item.id) }
                    .buttonStyle(.glassProminent)
                    .tint(actionTint)
            }
        }
        .padding(14)
        .background(accent.opacity(0.19), in: RoundedRectangle(cornerRadius: 12))
    }

    private var settings: some View {
        @Bindable var provider = model.settings
        return VStack(alignment: .leading, spacing: 16) {
            Text("DiveSky settings").font(.title2.bold())
            LabeledContent("Accessibility") {
                if model.trusted {
                    Label("Enabled", systemImage: "checkmark.circle")
                } else {
                    Button("Grant access", action: model.requestAccessibility)
                }
            }
            LabeledContent("Window text") {
                Button("Screen Recording access", action: model.requestCapture)
            }
            Toggle("Require “\(model.addressWord)” before each spoken command", isOn: $model.requireAddress)
                .disabled(model.busy || model.voiceSession)
                .help("Stop always works. Turn this off in a quiet room for hands-free sequences.")
            Toggle("Measure window changes after navigation and arrows", isOn: $model.measureChanges)
                .help("Capture the selected window around each move for this run. Frames stay on this Mac.")
            Picker("Speech language", selection: $model.locale) {
                Text("English (US)").tag("en-US")
                Text("Русский").tag("ru-RU")
                Text("Polski").tag("pl-PL")
            }
            .disabled(model.voiceSession)
            if model.locale == "en-US" {
                HStack {
                    Button("Prepare English speech", action: model.prepareSpeech)
                        .disabled(model.preparing || model.voiceSession)
                    Text(model.assetStatus.isEmpty ? "Optional Apple download for local transcription." : model.assetStatus)
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Toggle("Direct commands only", isOn: $provider.commandsOnly)
                .disabled(model.busy || provider.checking)
                .help("Handle supported commands on this Mac without asking a model.")
            if provider.commandsOnly {
                Text("The planner is off. Unrecognized commands stop here.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Picker("Planner", selection: $provider.plannerBackend) {
                    ForEach(PlannerBackend.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                if provider.plannerBackend == .apple {
                    LabeledContent("Apple Intelligence") {
                        Text(provider.modelAvailable ? "Available" : "Unavailable")
                            .foregroundStyle(.secondary)
                    }
                } else if provider.plannerBackend.isRemote {
                    if provider.plannerBackend == .openAI {
                        TextField("OpenAI model", text: $provider.openAIModel)
                        SecureField("OpenAI API key", text: $provider.openAIKey)
                    } else {
                        TextField("Anthropic model", text: $provider.anthropicModel)
                        SecureField("Anthropic API key", text: $provider.anthropicKey)
                    }
                    Toggle("Offer a window image for review", isOn: $provider.shareRemoteImage)
                    Text("Keys stay in memory until quit. Review every outgoing observation. A connection test sends only a sample task and may incur API charges.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    TextField("Downloaded Ollama model", text: $provider.ollamaModel)
                        .help("DiveSky contacts the Ollama server on 127.0.0.1")
                    Toggle("Include window images", isOn: $provider.allowVision)
                        .help("Requires Screen Recording access and an Ollama vision model")
                }
                if provider.plannerBackend != .apple {
                    HStack {
                        Button("Test connection", action: provider.checkConnection)
                            .disabled(provider.checking || (provider.plannerBackend.isRemote && provider.providerKey.isEmpty))
                        if provider.checking, let request = model.thinking {
                            ThinkingIndicator(request: request, concurrent: model.concurrentRequests)
                        } else {
                            Text(provider.connectionStatus).font(.caption).lineLimit(3)
                        }
                    }
                }
            }
            if hotKey.registered {
                LabeledContent("Open or stop") { Text("⇧⌘.").monospaced() }
            }
            if hotKey.voiceRegistered {
                LabeledContent("Toggle voice") { Text("⌥⌘.").monospaced() }
            }
            HStack {
                Spacer()
                Button("Done") { showSettings = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 430)
    }

    private func connect() {
        let frontmost = NSWorkspace.shared.frontmostApplication
        model.chooseFrontmost(frontmost)
        model.reveal = {
            NSApp.activate()
            openWindow(id: "console")
        }
        hotKey.action = { [weak model] in
            guard let model else { return }
            if model.showHUD || model.settings.checking {
                model.stop()
            } else {
                model.chooseFrontmost(NSWorkspace.shared.frontmostApplication)
                model.reveal?()
            }
        }
        hotKey.voiceAction = { [weak model] in
            guard let model else { return }
            if !model.voiceSession && !model.busy {
                model.chooseFrontmost(NSWorkspace.shared.frontmostApplication, replace: true)
            }
            model.toggleSpeech()
        }
        hotKey.install()
        model.sessionChanged = { [weak model, weak hud] in
            if let model { hud?.update(model: model) }
        }
        hud.prepare(model: model)
        hud.update(model: model)
    }
}
