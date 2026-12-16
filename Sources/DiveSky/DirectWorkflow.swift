import AppKit
import DiveSkyCore

extension Action {
    var canMeasureChange: Bool {
        switch self {
        case .scroll, .key(.up), .key(.down), .key(.left), .key(.right), .navigate: true
        default: false
        }
    }
}

/// Owns the lifetime of a single direct workflow, including any optional
/// frame sample. No command, screen content or credentials are persisted.
@MainActor
struct DirectWorkflow {
    enum Observation {
        case disabled, unchanged, changed(Double)
    }

    let desktop: Desktop
    let target: DesktopApp
    let inputGuard: InputGuard

    func run(_ actions: ArraySlice<Action>, origin: pid_t?, followUp: Bool,
             measureSince: ContinuousClock.Instant?,
             onSearch: (Bool) -> Void, dispatch: (Action, pid_t?) async throws -> Void) async throws -> Observation {
        if followUp {
            try await desktop.validateWindow(target)
        } else if actions.count > 1 || (actions.first != .inspect && actions.first != .readWindow) {
            try await desktop.pin(target)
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
            if action == .navigate(.musicSearch) || action == .navigate(.find) {
                let confirmed = try await desktop.searchFocused(target, inputGuard: inputGuard)
                onSearch(confirmed)
                if !confirmed && index + 1 < actions.count {
                    throw DesktopError.unsupported("Search focus could not be verified. Remaining actions were cancelled.")
                }
            }
        }
        guard let probe else { return .disabled }
        let delay = await probe.value
        try Task.checkCancellation()
        return delay.map(Observation.changed) ?? .unchanged
    }
}
