import CoreGraphics
import Foundation
import Testing
@testable import DiveSky
@testable import DiveSkyCore

private func expectClarification(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) {
    if case .clarify = IntentRouter.route(text) { return }
    Issue.record("Expected clarification for \(text)", sourceLocation: sourceLocation)
}

@Test func numberAndDirectionAreIndependentSlots() {
    for value in ["300px", "300 px", "300 pixels", "three hundred pixels"] {
        #expect(IntentRouter.route("Could you scroll \(value) up twice?") ==
                .direct(Array(repeating: .scrollBy(.up, .pixels(300)), count: 2)))
    }
    #expect(IntentRouter.route("scroll down by two thousand three hundred and forty-five pixels") ==
            .direct([.scrollBy(.down, .pixels(2345))]))
    #expect(IntentRouter.route("scroll down two pages") == .direct([.scroll(.down), .scroll(.down)]))
    #expect(IntentRouter.route("go down") == .direct([.key(.down)]))
    #expect(IntentRouter.route("move the page down") == .direct([.scroll(.down)]))
    #expect(IntentRouter.route("go right three times") == .direct(Array(repeating: .key(.right), count: 3)))
}

@Test func rejectInvalidOrConflictingAmountsBeforeDispatch() {
    for phrase in ["scroll down one hundred thousand pixels", "scroll down 0px", "scroll up 1.5 pixels",
                   "scroll down -2 px", "scroll up 3001px", "scroll down 0 times",
                   "scroll down 13 times", "scroll up 999999999999999999999999999999999 times",
                   "scroll down 3000px three times", "scroll up 3000px twice then scroll down 1px",
                   "scroll half a page up 200px", "scroll down twice twice", "scroll three pages up twice",
                   "scroll down and up", "scroll up down", "scroll down one two pixels"] {
        expectClarification(phrase)
    }
}

@Test func navigationContextContainsNoTextAndPreservesUnits() {
    let last = FollowUp(.scrollBy(.down, .pixels(225)))
    #expect(IntentRouter.route("same again", previous: last) == .followUp(.scrollBy(.down, .pixels(225))))
    #expect(IntentRouter.route("the other way", previous: last) == .followUp(.scrollBy(.up, .pixels(225))))
    #expect(IntentRouter.route("a bit more", previous: last) == .followUp(.scrollBy(.down, .small)))
    #expect(IntentRouter.route("a little further", previous: .scroll(.up)) == .followUp(.scrollBy(.up, .small)))
    #expect(FollowUp(.shortcut(.paste)) == nil)
    #expect(FollowUp(.type("sample")) == nil)
    expectClarification("a little more")
    expectClarification("another 90 pixels")
    #expect(IntentRouter.route("another ninety pixels", previous: last) == .followUp(.scrollBy(.down, .pixels(90))))
    #expect(IntentRouter.route("keep scrolling", previous: .scroll(.up)) == .followUp(.scroll(.up)))
    #expect(IntentRouter.route("another half page", previous: .scroll(.up)) == .followUp(.scrollBy(.up, .half)))
    #expect(IntentRouter.route("scroll up 25px then another 40 pixels") ==
            .direct([.scrollBy(.up, .pixels(25)), .scrollBy(.up, .pixels(40))]))
}

@Test func phrasalVerbsAreNotDirections() {
    #expect(IntentRouter.route("Bring up Photos") == .direct([.open("Photos")]))
    #expect(IntentRouter.route("Open up Pages") == .direct([.open("Pages")]))
    #expect(IntentRouter.route("Open Visual Studio Code") == .direct([.open("Visual Studio Code")]))
    #expect(IntentRouter.route("Keep going a little further down") == .direct([.scrollBy(.down, .small)]))
    #expect(IntentRouter.route("Show me what's further below") == .direct([.scroll(.down)]))
    #expect(IntentRouter.route("Show me what's below the button") == .plan)
    #expect(IntentRouter.route("what happens if I press return") == .plan)
    #expect(CommandParser.readOnly("Please explain how to paste"))
    #expect(CommandParser.readOnly("Show me which tab contains my invoice"))
}

@Test func noChainingIntoAnUnverifiedDestination() {
    for phrase in ["click OK then press Return", "switch to next tab then paste", "refresh and click Save",
                   "go back then type hello", "close tab then type hello", "open GitHub and delete the repo",
                   "click Save and Delete", "press command q", "press command shift option q",
                   "click the second button", "click \"Save\" then click “Cancel”", "click “Save"] {
        expectClarification(phrase)
    }
    #expect(IntentRouter.route("scroll down then go back to the top") ==
            .direct([.scroll(.down), .navigate(.top)]))
}

@Test func speechRepairsNeverChangeLiterals() {
    #expect(IntentRouter.route("open spot if i", spoken: true) == .direct([.open("Spotify")]))
    #expect(IntentRouter.route("open calender", spoken: false) == .direct([.open("calender")]))
    #expect(IntentRouter.route("open calender", spoken: true) == .direct([.open("Calendar")]))
    #expect(IntentRouter.route("scrawl down", spoken: true) == .direct([.scroll(.down)]))
    for value in ["Spot if I", "Café Łódź", "write, then press return", "don't open Mail!", "A  B", "a\nb"] {
        #expect(IntentRouter.route("please type \(value)", spoken: true) == .direct([.type(value)]))
        #expect(IntentRouter.route("find on this page: \(value)", spoken: true) ==
                .direct([.navigate(.find), .type(value)]))
    }
}

@Test func vocabularyUsesOnlyBoundedAppNames() {
    for language in ["en", "ru", "pl"] {
        let hints = SpeechVocabulary.hints(language: language, appName: "ExampleApp")
        #expect(hints.contains("ExampleApp"))
        #expect(hints.count < 100)
        #expect(Set(hints).count == hints.count)
        #expect(!SpeechVocabulary.hints(language: language, appName: "private@example.org").contains("private@example.org"))
    }
}

@Test func keyboardRequestsUseTheSameClosedSet() throws {
    for text in ["cmd+c", "⌘C", "press command plus c", "copy what I selected"] {
        #expect(IntentRouter.route(text) == .direct([.shortcut(.copy)]))
    }
    #expect(IntentRouter.route("shift command T") == .direct([.shortcut(.reopenTab)]))
    #expect(IntentRouter.route("control shift tab") == .direct([.navigate(.previousTab)]))
    for shortcut in Shortcut.allCases {
        _ = try shortcut.event(in: "com.apple.Safari")
        #expect(ActionReview.needsApproval(.shortcut(shortcut), planned: true))
        if shortcut.browserOnly {
            #expect(throws: DesktopError.self) { _ = try shortcut.event(in: "com.apple.TextEdit") }
        }
    }
    #expect(ActionReview.needsApproval(.shortcut(.paste), planned: false))
}

@Test func quotedControlNamesAreLiteral() {
    let label = "Save and then close"
    #expect(IntentRouter.route("click the button “\(label)”") == .direct([.press("the button “\(label)”")]))
    let one = Control(id: 1, role: "AXButton", name: "Delete")
    let two = Control(id: 2, role: "AXButton", name: "#1")
    #expect(ControlQuery("button \"#1\"").resolve(among: [one, two]) == .found(two))
    #expect(ControlQuery("button \"next to Search\"").spatial == nil)
    #expect(ControlQuery("button \"Delete\"").resolve(among: [Control(id: 1, role: "AXButton", name: "Delete all")]) == .missing)
}

@Test func calendarOffsetUsesTheRightViewAndBundle() {
    let steps: [Action] = [.navigate(.week), .navigate(.today), .navigate(.nextPeriod), .navigate(.nextPeriod)]
    #expect(IntentRouter.route("show me two weeks from now") == .direct([.open("Calendar")] + steps))
    #expect(IntentRouter.route("show me two weeks from now", bundle: "com.apple.iCal") == .direct(steps))
    #expect(IntentRouter.route("show me tomorrow in Calendar", bundle: "com.spotify.client") ==
            .direct([.open("Calendar"), .navigate(.day), .navigate(.today), .navigate(.nextPeriod)]))
}

@Test func measuredWheelUsesDirectionAndWindowScale() {
    #expect(BrowserScroll.measured(.up, .small).pixels(height: 500) == 90)
    #expect(BrowserScroll.measured(.down, .half).pixels(height: 600) == -300)
    #expect(BrowserScroll.measured(.down, .pixels(370)).pixels(height: 900) == -370)
    #expect(BrowserScroll.measured(.up, .pixels(Int.max)).pixels(height: 900) == 3000)
}

@Test func ambiguousEnterDoesNotPressAKeyOrInsertText() {
    expectClarification("Enter a new room")
    expectClarification("Input my name")
    #expect(IntentRouter.route("Enter text: Room 3") == .direct([.type("Room 3")]))
    #expect(IntentRouter.route("Press Enter") == .direct([.key(.enter)]))
}
