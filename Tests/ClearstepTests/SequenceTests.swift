import ClearstepCore
import Testing
@testable import Clearstep

@MainActor
@Test func stopDuringBatchPreventsFurtherDispatch() async throws {
    let moves = Array(repeating: Action.key(.down), count: 12)
    var sent: [Action] = []
    let batch = Task { @MainActor in
        try await DirectSequence.send(moves[...], stillInControl: { true }) { _, action in
            sent.append(action)
            if sent.count == 1 { withUnsafeCurrentTask { $0?.cancel() } }
        }
    }
    do {
        try await batch.value
        Issue.record("The cancelled batch completed")
    } catch is CancellationError {}
    #expect(sent == [.key(.down)])
}

@MainActor
@Test func manualTakeoverPreventsNextAction() async throws {
    var sent: [Action] = []
    do {
        try await DirectSequence.send([.key(.right), .key(.up)], stillInControl: { false }) { _, action in
            sent.append(action)
        }
        Issue.record("The batch continued after manual input")
    } catch DesktopError.intervened {}
    #expect(sent == [.key(.right)])
}
