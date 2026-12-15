import DiveSkyCore

/// Keep pacing and takeover checks in the same loop that performs the actions.
@MainActor
enum DirectSequence {
    static func send(_ actions: ArraySlice<Action>, stillInControl: () -> Bool,
                     dispatch: (Int, Action) async throws -> Void) async throws {
        for (index, action) in actions.enumerated() {
            if index > 0 {
                try await Task.sleep(for: .milliseconds(85))
            }
            try Task.checkCancellation()
            guard stillInControl() else { throw DesktopError.intervened }
            try await dispatch(index, action)
        }
    }
}
