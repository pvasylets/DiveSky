import AppKit
import DiveSkyCore

/// Apply the same restrictions to every provider, including local ones.
/// Record history only after an action has passed review and been dispatched.
struct PlanProgress {
    static let maximum = 8
    private(set) var history: [String] = []
    private(set) var inserted = false
    var canContinue: Bool { !inserted && history.count < Self.maximum }

    func validate(_ action: Action, description: String, readOnly: Bool) throws {
        guard canContinue, !readOnly, ActionReview.needsApproval(action, planned: true) else {
            throw DesktopError.unsupported("The model proposed an action outside this request. No input was sent.")
        }
        guard history.last != description else {
            throw DesktopError.unsupported("The planner repeated an action. Inspect the result before continuing.")
        }
    }

    mutating func record(_ action: Action, description: String) {
        history.append(description)
        if case .type = action { inserted = true }
    }
}

@MainActor
struct PlanRunner {
    enum Result {
        case inserted, finished(Int), limit, answer(String), question(String)
    }

    let desktop: Desktop
    let settings: PlannerSettings

    func run(goal: String, app: DesktopApp, observe: (DesktopSnapshot) -> Void,
             disclose: (String, String, NSImage?) async throws -> Bool,
             dispatch: (Action, WindowReader.Frame?, String?, InputGuard) async throws -> Void) async throws -> Result {
        try settings.requirePlanner()
        let backend = settings.plannerBackend
        guard backend != .apple || settings.modelAvailable else {
            throw DesktopError.unsupported("Couldn’t match a direct command. Try “show controls” or select Ollama in Settings.")
        }
        let model = settings.providerModel
        let key = settings.providerKey
        if backend.isRemote && key.isEmpty { throw DesktopError.unsupported("Enter an API key in Settings.") }
        let drafting = IntentRouter.isDraft(goal)
        let usesImages = settings.includeFrame && !drafting
        let readOnly = !drafting && CommandParser.readOnly(goal)
        try await desktop.pin(app)
        var progress = PlanProgress()
        while progress.canContinue {
            try Task.checkCancellation()
            try await desktop.validateWindow(app)
            let snapshot = try await desktop.inspect(app)
            try Task.checkCancellation()
            observe(snapshot)
            let frame = usesImages && settings.includeFrame
                ? try await WindowReader.capture(app: app, title: snapshot.title) : nil
            let image = frame?.jpeg
            if frame != nil && image == nil {
                throw DesktopError.unsupported("Could not encode the selected window. No request was sent.")
            }
            if backend.isRemote {
                let labels = snapshot.controls.filter(\.enabled).prefix(drafting || (readOnly && frame != nil) ? 0 : 72)
                    .map { "#\($0.id) \($0.role) · \($0.name)" }
                let contents = ([goal, app.name] + Array(progress.history.suffix(4)) + labels).joined(separator: "\n")
                let preview = frame.map { NSImage(cgImage: $0.image, size: .zero) }
                try Task.checkCancellation()
                guard try await disclose(backend.rawValue, contents, preview) else { throw CancellationError() }
            }
            try Task.checkCancellation()
            guard !settings.commandsOnly, backend == settings.plannerBackend, model == settings.providerModel,
                  image == nil || settings.includeFrame else { throw CancellationError() }
            let input = InputGuard()
            let step = try await settings.planner.next(goal: goal, app: app.name, controls: snapshot.controls,
                steps: progress.history, backend: backend, ollamaModel: model, image: image, apiKey: key)
            try Task.checkCancellation()
            guard !settings.commandsOnly, backend == settings.plannerBackend else { throw CancellationError() }
            switch step {
            case .action(let action):
                try input.check()
                let description: String
                if case .press(let selector) = action {
                    description = try await desktop.resolve(selector, on: app, rescan: false).name
                } else {
                    description = action.label
                }
                try progress.validate(action, description: description, readOnly: readOnly)
                try await desktop.validateWindow(app)
                try input.check()
                try await dispatch(action, frame, snapshot.title, input)
                progress.record(action, description: description)
                if progress.inserted { return .inserted }
                if progress.canContinue { try await Task.sleep(for: .milliseconds(90)) }
            case .finished: return .finished(progress.history.count)
            case .answer(let text): return .answer(text)
            case .question(let text): return .question(text)
            }
        }
        return .limit
    }
}
