import AppKit
import DiveSkyCore

/// Navigate only to known destinations, otherwise ask the live accessibility
/// tree for an enabled control. Opening an editor still requires a binding.
@MainActor
struct SurfaceWorkflow {
    enum Result {
        case focused(InputGuard)
        case mediaRequired
        case editor(UUID)
        case dispatched
    }

    let desktop: Desktop
    let app: DesktopApp

    func run(_ intent: SurfaceIntent, input: InputGuard, origin: pid_t?, hasDraft: Bool,
             review: @MainActor @Sendable (Control) async throws -> InputGuard) async throws -> Result {
        guard !hasDraft || (intent != .compose && intent != .dictate) else {
            throw DesktopError.unsupported("Resume the existing draft or discard it before starting a new one.")
        }
        try input.check()
        try await AppLauncher.activate(app, from: origin)
        try input.check()

        var editorGuard = input
        if AppLauncher.browsers.contains(app.bundle), intent != .search, intent != .dictate,
           let address = try await desktop.browserLocation(app, input: input),
           let destination = SiteNavigation.destination(for: intent, at: address) {
            try input.check()
            let opened = try await AppLauncher.visit(destination, using: app)
            guard opened == app else { throw DesktopError.stale }
            if intent == .compose {
                try await desktop.waitForDestination(destination, in: app, input: input)
            }
        } else if intent != .dictate {
            let outcome = try await desktop.activateSurface(intent, on: app, input: input, review: review)
            editorGuard = outcome.guardAfterReview
            if intent == .search { return .focused(editorGuard) }
            if outcome.needsMedia { return .mediaRequired }
        }
        guard intent == .compose || intent == .dictate else { return .dispatched }
        let id = try await desktop.bindEditor(app, composer: intent == .compose, input: editorGuard)
        try editorGuard.check()
        return .editor(id)
    }
}
