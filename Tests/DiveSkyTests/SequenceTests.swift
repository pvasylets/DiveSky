import DiveSkyCore
import Testing
@testable import DiveSky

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
        try await DirectSequence.send([.key(.right), .key(.up)], stillInControl: { sent.isEmpty }) { _, action in
            sent.append(action)
        }
        Issue.record("The batch continued after manual input")
    } catch DesktopError.intervened {}
    #expect(sent == [.key(.right)])
}

@MainActor
@Test func takeoverBeforeDispatchStopsTheFirstAction() async {
    await #expect(throws: DesktopError.self) {
        try await DirectSequence.send([.type("draft")], stillInControl: { false }) { _, _ in
            Issue.record("Input escaped into a changed target")
        }
    }
}

@Test func tabDocumentTitleWindowAndProcessArePartOfTheAnchor() {
    func window(_ id: Int = 1, pid: Int32 = 8, title: String = "Search", document: String? = "a") -> WindowIdentity<Int> {
        WindowIdentity(pid: pid, element: id, title: title, document: document)
    }
    #expect(window() == window())
    #expect(window() != window(2))
    #expect(window() != window(pid: 9))
    #expect(window() != window(title: "Settings"))
    #expect(window() != window(document: "b"))
    #expect(window() != window(document: nil))
}

@Test func browserWheelIsBoundedAndSymmetric() {
    #expect(BrowserScroll(.key(.down)) == nil)
    #expect(BrowserScroll(.scroll(.down))?.pixels(height: 800) == -520)
    #expect(BrowserScroll(.scroll(.up))?.pixels(height: 800) == 520)
    #expect(BrowserScroll(.scroll(.down))?.pixels(height: 4500) == -1200)
    #expect(BrowserScroll(.navigate(.top))?.pixels(height: 800) == 30_000)
}

@Test func searchProofExcludesGenericAndProtectedFields() {
    #expect(TextFocus.isSearch(role: "AXTextField", subrole: "AXSearchField", label: ""))
    #expect(TextFocus.isSearch(role: "AXComboBox", subrole: nil, label: "Пошук"))
    #expect(!TextFocus.isSearch(role: "AXTextField", subrole: nil, label: "Comment"))
    #expect(!TextFocus.isSearch(role: "AXTextField", subrole: "AXSecureTextField", label: "Search"))
    #expect(!TextFocus.allowsTyping(role: "AXButton", subrole: nil))
    #expect(!TextFocus.allowsTyping(role: "AXTextField", subrole: "AXSecureTextField"))
}

@Test func searchProofMatchesWordsAcrossLanguages() {
    for label in ["Find in page", "Знайти на сторінці", "Поиск…", "Szukaj", "Search:"] {
        #expect(TextFocus.isSearch(role: "AXTextField", subrole: nil, label: label))
    }
    for label in ["Research notes", "Pathfinder", "findings", "суперпоиск", "searchable"] {
        #expect(!TextFocus.isSearch(role: "AXTextField", subrole: nil, label: label))
    }
}
