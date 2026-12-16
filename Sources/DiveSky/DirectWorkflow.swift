import AppKit
import DiveSkyCore

extension Action {
    var canMeasureChange: Bool {
        switch self {
        case .scroll, .scrollBy, .shortcut, .key(.up), .key(.down), .key(.left), .key(.right), .navigate: true
        default: false
        }
    }
}

/// Owns the lifetime of a single direct workflow, including any optional
/// frame sample. No command, screen content or credentials are persisted.
@MainActor
final class DirectWorkflow {
    enum Observation {
        case disabled, unchanged, changed(Double)
    }

    let desktop: Desktop
    let target: DesktopApp
    private(set) var inputGuard: InputGuard

    init(desktop: Desktop, target: DesktopApp, inputGuard: InputGuard) {
        self.desktop = desktop
        self.target = target
        self.inputGuard = inputGuard
    }

    // Only the guard captured at consent and used to verify search focus
    // may replace the pre-review HID timestamp for a following search term.
    func searchFocused(_ verified: InputGuard) { inputGuard = verified }

    func run(_ actions: ArraySlice<Action>, origin: pid_t?, followUp: Bool, verifiedPage: Bool,
             measureSince: ContinuousClock.Instant?,
             onSearch: () -> Void, dispatch: (Action, pid_t?) async throws -> Void) async throws -> Observation {
        let scrolling: Bool = switch actions.last {
        case .scroll, .scrollBy: true
        default: false
        }
        if followUp && scrolling {
            try await desktop.validateScrollDocument(target, input: inputGuard)
        } else if followUp || verifiedPage {
            // Do not re-pin a different tab after verifying a URL.
            try await desktop.validateWindow(target)
        } else if actions.count > 1 || (actions.first != .inspect && actions.first != .readWindow) {
            try await desktop.pin(target)
        }
        if actions.count > 1, actions.first == .navigate(.previousTab) || actions.first == .navigate(.nextTab) {
            guard AppLauncher.browsers.contains(target.bundle) else { throw DesktopError.stale }
        }
        let baseline: WindowReader.Frame?
        if measureSince != nil {
            try inputGuard.check()
            try await AppLauncher.activate(target, from: origin)
            let title = try await desktop.windowTitle(target)
            baseline = try await WindowReader.capture(app: target, title: title)
        } else {
            baseline = nil
        }
        var probe: Task<Double?, Never>?
        defer { probe?.cancel() }
        var previous: Action?
        try await DirectSequence.send(actions, stillInControl: { inputGuard.unchanged }) { index, action in
            if previous == .key(.newDocument) {
                try await desktop.pin(target, expectingNewDocument: true)
            } else if actions.count > 1 {
                try await desktop.validateWindow(target)
            }
            try inputGuard.check()
            try await dispatch(action, index == 0 ? origin : nil)
            previous = action
            if let baseline, let measureSince, index == 0 {
                probe = Task { await WindowReader.changeDelay(from: baseline, app: target, since: measureSince) }
            }
            if (action == .navigate(.nextTab) || action == .navigate(.previousTab)),
               AppLauncher.browsers.contains(target.bundle) {
                try await desktop.pinSwitchedTab(target, input: inputGuard)
            }
            if action == .navigate(.musicSearch) || action == .navigate(.find) {
                // Even a standalone search must succeed before the console
                // remembers it as a target for “again” or “back”.
                try await desktop.requireSearchFocus(target, inputGuard: inputGuard)
                onSearch()
            }
        }
        if scrolling { await desktop.rememberScrollDocument(target) }
        guard let probe else { return .disabled }
        let delay = await probe.value
        try Task.checkCancellation()
        return delay.map(Observation.changed) ?? .unchanged
    }
}
