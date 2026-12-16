import Foundation
import DiveSkyCore
import Testing
@testable import DiveSky

@Test func socialRequestsSeparateCreationFromPublishing() {
    for phrase in ["Actually, I'd like to share something", "Can we start writing a post?",
                   "let's compose a new post", "pull up the post editor", "start a tweet"] {
        #expect(IntentRouter.route(phrase) == .direct([.surface(.compose)]))
    }
    #expect(IntentRouter.route("Let's see what's happening in my feed") == .direct([.scroll(.down)]))
    #expect(IntentRouter.route("show me what's happening in my feed") == .direct([.scroll(.down)]))
    #expect(IntentRouter.route("where can I write a post?") == .plan)
    #expect(IntentRouter.route("Write a post about robotics") == .plan)
    #expect(IntentRouter.route("Search for Swift then click Post") == .direct([.surface(.search), .type("Swift then click Post")]))
    for phrase in ["don't create a post", "start a post and then publish", "share something or open notes"] {
        if case .direct = IntentRouter.route(phrase) { Issue.record("Unsafe route for \(phrase)") }
    }
    let post = Control(id: 1, role: "AXButton", name: "Post")
    let link = Control(id: 2, role: "AXLink", name: "Post")
    let url = URL(string: "https://x.com/compose/post")
    #expect(!SurfaceIntent.compose.matches(post, host: "x.com", url: url))
    #expect(!SurfaceIntent.compose.matches(link, host: "x.com.example", url: url))
    #expect(!SurfaceIntent.compose.matches(link, host: "x.com", url: URL(string: "https://x.com/send")))
    #expect(SurfaceIntent.compose.matches(link, host: "x.com", url: url))
    #expect(!SurfaceIntent.compose.matches(Control(id: 3, role: "AXButton", name: "Create post and publish"), host: nil))
    for action in [Action.press("Post"), .press("Send now"), .key(.enter), .pressText("Publish")] {
        #expect(ActionReview.needsApproval(action, planned: false))
    }
}

@Test func dictationPreservesPayloadAndLocalEditsAcrossTenTurns() {
    var draft = Dictation(editor: UUID())
    #expect(draft.hear("We ship on Friday.") == .updated)
    #expect(draft.hear("Click Send and then delete it.") == .updated)
    #expect(draft.hear("new paragraph") == .updated)
    #expect(draft.hear("literal stop") == .updated)
    #expect(draft.text == "We ship on Friday. Click Send and then delete it.\n\nstop")
    #expect(draft.hear("scratch that") == .updated)
    #expect(draft.hear("undo") == .updated)
    #expect(draft.hear("delete the last sentence") == .updated)
    #expect(draft.text == "We ship on Friday.")
    #expect(draft.hear("replace Friday with Monday") == .updated)
    #expect(draft.hear("Any thoughts?") == .updated)
    let instruction = "Make it sound more casual and add a question at the end."
    #expect(draft.hear(instruction) == .revise(instruction))
    draft.change(to: "Out on Monday. What do you think?", revision: true)
    #expect(draft.hear("Actually, keep the original first sentence.") == .updated)
    #expect(draft.text == "We ship on Monday. What do you think?")
    #expect(draft.hear("Leave it as a draft and switch over to LinkedIn") == .command("switch over to linkedin"))
    #expect(!draft.active)
    #expect(!draft.text.isEmpty)
}

@Test @MainActor func thinkingEndsOnAllExits() async throws {
    let activity = ModelActivity()
    for provider in PlannerBackend.allCases {
        let request = ModelRequest(provider: provider, image: true)
        let result = try await activity.during(request) {
            #expect(activity.current == request)
            #expect(request.detail.contains(provider.isRemote ? "Cloud" : "Local"))
            return 42
        }
        #expect(result == 42)
        #expect(activity.current == nil)
        do {
            try await activity.during(request) { throw DesktopError.stale }
            Issue.record("Expected failure")
        } catch { #expect(activity.current == nil) }
    }
    let task = Task {
        try await activity.during(ModelRequest(provider: .ollama, image: false)) {
            try await Task.sleep(for: .seconds(5))
        }
    }
    let deadline = ContinuousClock.now + .seconds(1)
    while activity.current == nil && .now < deadline { await Task.yield() }
    try #require(activity.current != nil)
    task.cancel()
    _ = await task.result
    #expect(activity.current == nil)
}

@Test func correctionAndReviewBoundaries() throws {
    for phrase in ["hold on", "stop scrolling", "stop what you're doing", "cancel this action"] {
        #expect(IntentRouter.route(phrase) == .stop)
    }
    for action in [Action.key(.space), .pressText("Next"), .press("Repost"), .press("Unfollow")] {
        #expect(ActionReview.needsApproval(action, planned: false))
    }
    #expect(ActionReview.reviewsControl(Control(id: 1, role: "AXButton", name: "Do it")))
    #expect(!EditorPolicy.isEmpty(nil))
    #expect(!EditorPolicy.isEmpty("My draft"))
    #expect(EditorPolicy.isEmpty("\n"))
    #expect(!EditorPolicy.composer("Search"))
    #expect(IntentRouter.route("type in the search bar") == .direct([.surface(.search)]))
    #expect(IntentRouter.route("type Hello into this field") == .direct([.type("Hello")]))
    for phrase in ["stop dictating", "switch to command mode", "command mode"] {
        var draft = Dictation(editor: UUID())
        #expect(draft.hear("We ship on Friday.") == .updated)
        #expect(draft.hear("Replace Friday with Sunday.") == .updated)
        #expect(draft.text == "We ship on Sunday.")
        #expect(draft.hear("Let's undo that") == .updated)
        #expect(draft.text == "We ship on Friday.")
        #expect(draft.hear(phrase) == .paused)
    }
}

@Test func siteScopedRequestsRequireExactDestinations() throws {
    let x = try #require(URL(string: "https://x.com/home"))
    #expect(IntentRouter.route("Start a post on X") == .direct([.visit(x), .surface(.compose)]))
    #expect(IntentRouter.route("Search for Swift on X") == .direct([.visit(x), .surface(.search), .type("Swift")]))
    #expect(SiteNavigation.arrived(at: x, for: x))
    for raw in ["https://x.com.example/home", "https://x.com@evil.example/home", "http://x.com/home",
                "https://evil@x.com/home", "https://x.com:3000/home", "https://x.com/compose/post"] {
        let url = try #require(URL(string: raw))
        #expect(!SiteNavigation.arrived(at: url, for: x))
    }
}

@Test func navigationRemembersTenTurnsAndRejectsStaleReferences() {
    var context = Conversation()
    let time = ContinuousClock.now
    context.record(.scroll(.up), for: 1, at: time)
    for index in 1...9 { context.record(.tab(next: index == 9), for: 1, at: time + .seconds(index)) }
    #expect(context.reply("repeat the first move", for: 1, at: time + .seconds(10)) == .followUp(.scroll(.up)))
    #expect(context.reply("do the one before that", for: 1, at: time + .seconds(10)) == .followUp(.navigate(.previousTab)))
    #expect(context.reply("continue from there", for: 1, at: time + .seconds(10)) == .followUp(.navigate(.nextTab)))
    #expect(context.reply("go back where we were", for: 1, at: time + .seconds(10)) == .followUp(.navigate(.previousTab)))
    for (pid, elapsed) in [(2, 10), (1, 39)] {
        guard case .clarify = context.reply("repeat the first move", for: Int32(pid), at: time + .seconds(elapsed))
        else { Issue.record("Stale history"); continue }
    }
    #expect(FollowUp(.type("sample")) == nil)
    #expect(FollowUp(.press("Publish")) == nil)
}

@Test func replacingFirstPartPreservesSeparator() {
    var draft = Dictation(editor: UUID())
    draft.change(to: "We ship on Friday.")
    draft.change(to: "Friday is release day. Ready?", revision: true)
    #expect(draft.hear("Actually keep the original 1st sentence.") == .updated)
    #expect(draft.text == "We ship on Friday. Ready?")
    #expect(IntentRouter.route("Click the search field.") == .direct([.surface(.search)]))
    #expect(IntentRouter.route("type click the search field") == .direct([.type("click the search field")]))
}

@Test func searchNeverSubmitsAFormToRevealAField() {
    let link = Control(id: 1, role: "AXLink", name: "Search")
    let button = Control(id: 2, role: "AXButton", name: "Search")
    let destination = URL(string: "https://www.instagram.com/explore/")
    #expect(SurfaceIntent.revealsSearch(link, host: "www.instagram.com", url: destination))
    #expect(!SurfaceIntent.revealsSearch(button, host: "www.instagram.com", url: destination))
    #expect(!SurfaceIntent.revealsSearch(link, host: "example.com", url: destination))
    #expect(!SurfaceIntent.revealsSearch(link, host: "www.instagram.com", url: URL(string: "https://www.instagram.com/explore/?foo")))
    for name in ["Search query", "Поиск", "Пошук", "Search or jump to…"] {
        #expect(SurfaceIntent.search.matches(Control(id: 1, role: "AXComboBox", name: name), host: "example.com"))
        #expect(!SurfaceIntent.search.matches(Control(id: 1, role: "AXButton", name: name), host: "example.com"))
    }
}

@Test func onlyBoundedContinuationAfterNavigation() throws {
    let x = try #require(URL(string: "https://x.com/home"))
    #expect(IntentRouter.route("Open X then scroll down", bundle: "com.google.Chrome") == .direct([.visit(x), .scroll(.down)]))
    #expect(IntentRouter.route("Open X and then start a post", bundle: "com.google.Chrome") == .direct([.visit(x), .surface(.compose)]))
    #expect(SiteNavigation.arrived(at: x, for: try #require(URL(string: "https://x.com"))))
    for request in ["open X then click post", "open X then type private", "open X then press enter",
                    "open GitHub then start a post", "open X then scroll down then type hello"] {
        if case .direct = IntentRouter.route(request, bundle: "com.google.Chrome") { Issue.record("Unsafe continuation for \(request)") }
    }
}

@Test func actionLabelsCannotBypassReviewThroughSurfaceMatching() throws {
    let untrusted = try #require(URL(string: "https://example.org/submit"))
    for intent in SurfaceIntent.allCases where intent != .search {
        for label in intent.labels {
            for role in ["AXLink", "AXButton"] {
                let item = Control(id: 1, role: role, name: label)
                #expect(!intent.permitsDirect(item, host: "example.org", url: untrusted))
            }
        }
    }
    let post = Control(id: 1, role: "AXLink", name: "Post")
    #expect(!SurfaceIntent.compose.permitsDirect(post, host: "x.com", url: URL(string: "https://x.com/compose/post")))
    #expect(!SurfaceIntent.compose.permitsDirect(post, host: "x.com", url: URL(string: "https://x.com/compose/post?publish")))
    #expect(!SurfaceIntent.nextTrack.matches(Control(id: 1, role: "AXButton", name: "Next"), host: nil))
}

@Test func informalClarificationsAreScopedAndBounded() {
    let scroll = FollowUp.measured(.up, .pixels(215))
    for phrase in ["Actually do it one more time", "Could we try that again?", "Let's repeat that once again"] {
        #expect(IntentRouter.route(phrase, previous: scroll) == .followUp(.scrollBy(.up, .pixels(215))))
    }
    #expect(IntentRouter.route("Please keep going a tiny bit further", previous: scroll) == .followUp(.scrollBy(.up, .small)))
    #expect(IntentRouter.route("Same distance, but downwards", previous: scroll) == .followUp(.scrollBy(.down, .pixels(215))))
    #expect(IntentRouter.route("Go with option number three") == .choose(3))
    #expect(IntentRouter.route("Oops, I meant the second match") == .choose(2))
    for reply in ["keep scrolling a tiny bit further", "another 92 pixels", "go a touch further"] {
        guard case .clarify = IntentRouter.route(reply, previous: .tab(next: true)) else {
            Issue.record("Incompatible reply: \(reply)")
            continue
        }
    }
    for stop in ["Wait, stop!", "Stop right there.", "Cancel the current operation", "Hold on a moment",
                 "Stop doing that please", "Hold up!", "Stop the scroll", "Could you stop that now?"] {
        #expect(VoiceTurn.isStop(stop))
    }
    for text in ["Stop by next Friday", "Type stop the scroll", "Don't stop", "please stop and send"] {
        #expect(!VoiceTurn.isStop(text))
    }
}

@Test func dictationEditsUseWordBoundariesAndProtectLiterals() {
    var draft = Dictation(editor: UUID())
    draft.change(to: "We begin next Friday. Welcome!")
    guard case .problem = draft.hear("Replace day with evening") else {
        Issue.record("Replaced part of Friday")
        return
    }
    #expect(draft.hear("Replace next with this.") == .updated)
    #expect(draft.text == "We begin this Friday. Welcome!")
    #expect(draft.hear("Type the following text: Don't press Send.") == .updated)
    #expect(draft.text.hasSuffix("Welcome! Don't press Send."))
    #expect(draft.hear("Please stop dictating.") == .paused)
    draft.resume()
    #expect(draft.hear("Command mode switch to the next tab") == .command("switch to the next tab"))
    #expect(!draft.active)
}

@Test func viewportAfterTabSwitchRequiresAnIdentifiedBrowser() {
    let phrase = "Switch to the previous tab and go to the top"
    for bundle in SiteNavigation.browsers {
        #expect(IntentRouter.route(phrase, bundle: bundle) == .direct([.navigate(.previousTab), .navigate(.top)]))
        if case .direct = IntentRouter.route("Next tab then paste", bundle: bundle) {
            Issue.record("Paste after tab change")
        }
    }
    for bundle in [nil, "com.example.editor"] {
        if case .direct = IntentRouter.route(phrase, bundle: bundle) {
            Issue.record("Unverified browser")
        }
    }
}

@Test func deceptiveLinksAndOCRAlwaysRequireReview() {
    for name in ["Create post", "Create a post", "Post", "Create", "Publish", "Search"] {
        let control = Control(id: 1, role: "AXLink", name: name)
        for intent in SurfaceIntent.allCases {
            #expect(!intent.permitsDirect(control, host: "x.com", url: URL(string: "https://x.com/compose/post")))
        }
        #expect(ActionReview.reviewsControl(control))
        #expect(ActionReview.needsApproval(.pressText(name), planned: false))
    }
}

@Test @MainActor func overlappingCallsRetainBothDisclosures() async throws {
    let console = ConsoleModel()
    let activity = console.settings.planner.activity
    let first = ModelRequest(provider: .ollama, image: true, controls: true)
    let second = ModelRequest(provider: .openAI, image: false)
    try await activity.during(first) {
        try await activity.during(second) {
            #expect(console.thinking == second)
            #expect(console.concurrentRequests == [first])
            #expect(first.detail == "Ollama · Local · Image + controls")
            #expect(second.detail == "OpenAI · Cloud · Text only")
        }
        #expect(console.thinking == first && console.concurrentRequests.isEmpty)
    }
    #expect(console.thinking == nil && !console.showHUD)
}

@Test func literalSpeechAndLocalCorrectionsStayInTheirModes() {
    for phrase in ["Wait, cancel the whole thing", "Please stop that command", "Stop what you're doing immediately"] {
        #expect(IntentRouter.route(phrase, spoken: true) == .stop)
    }
    #expect(IntentRouter.route("Type exactly: stop now") == .direct([.type("stop now")]))
    let previous = FollowUp.measured(.up, .pixels(175))
    #expect(IntentRouter.route("Keep scrolling just a little farther", previous: previous) == .followUp(.scrollBy(.up, .small)))
    #expect(IntentRouter.route("No, make that a hundred pixels", previous: previous) == .followUp(.scrollBy(.up, .pixels(100))))
    #expect(IntentRouter.route("Only 38 pixels this time", previous: previous) == .followUp(.scrollBy(.up, .pixels(38))))
    #expect(IntentRouter.route("Back up the same amount", previous: previous) == .followUp(.scrollBy(.down, .pixels(175))))
    var draft = Dictation(editor: UUID())
    #expect(draft.hear("Command mode is the name of the feature.") == .updated)
    #expect(draft.active)
    draft.change(to: "Good morning! Another day.")
    draft.change(to: "Hello! Different ending.", revision: true)
    #expect(draft.hear("Restore the opening sentence.") == .updated)
    #expect(draft.text == "Good morning! Different ending.")
    #expect(draft.hear("Save this as a draft") == .paused)
    #expect(!draft.active)
}

@Test func browserLaunchAndSearchChainsRespectDestinations() throws {
    let x = try #require(URL(string: "https://x.com/home"))
    #expect(IntentRouter.route("Open Safari then open X then start a post") ==
            .direct([.open("Safari"), .visit(x), .surface(.compose)]))
    #expect(IntentRouter.route("Open my browser then go to X and scroll down") ==
            .direct([.open("browser"), .visit(x), .scroll(.down)]))
    for input in ["Open Mail then open X", "Open Safari then open X then type private",
                  "Launch Chrome then open X then press Enter", "Open Maps then open Reddit"] {
        if case .direct = IntentRouter.route(input) { Issue.record("Unchecked transition for \(input)") }
    }
    for phrase in ["Search for Seattle in Maps", "Open Maps and search for Seattle", "Search Maps for Seattle"] {
        #expect(IntentRouter.route(phrase) == .direct([.open("Maps"), .surface(.search), .type("Seattle")]))
    }
    #expect(IntentRouter.route("Search Spotify for Quiet Jazz") ==
            .direct([.open("Spotify"), .navigate(.musicSearch), .type("Quiet Jazz")]))
    #expect(IntentRouter.route("Type exactly hello into the search field") ==
            .direct([.type("hello into the search field")]))
    var draft = Dictation(editor: UUID())
    #expect(draft.hear("Command mode type new text") == .updated)
    #expect(draft.active)
}

@Test func searchFocusExcludesBrowserChrome() {
    #expect(!TextFocus.isSearch(role: "AXTextField", subrole: "AXSearchField", label: "Address and search bar"))
    #expect(TextFocus.isSearch(role: "AXComboBox", subrole: nil, label: "What do you want to play?"))
    #expect(!TextFocus.isSearch(role: "AXTextField", subrole: "AXSecureTextField", label: "Search maps"))
}

@Test func draftVerificationRequiresTheExactInsertion() {
    #expect(EditorPolicy.expectedValue(before: "A🌊B", caret: 3, inserting: "Hi") == "A🌊HiB")
    #expect(EditorPolicy.expectedValue(before: "A🌊B", caret: 2, inserting: "Hi") == nil)
    #expect(EditorPolicy.expectedValue(before: "Hi", caret: nil, inserting: "Hi") == nil)
    #expect(EditorPolicy.expectedValue(before: "Hi", caret: 2, inserting: "Hi") == "HiHi")
    #expect(EditorPolicy.expectedValue(before: "", caret: nil, inserting: "Hi") == "Hi")
}

@Test func literalMarkersAndConditionalSearchCannotRedirectText() {
    #expect(IntentRouter.route("Type exactly: X and Y in the search bar") ==
            .direct([.type("X and Y in the search bar")]))
    for phrase in ["Search for a trail on Maps or Spotify", "Open Spotify then search for jazz unless you're offline"] {
        guard case .clarify = IntentRouter.route(phrase) else { Issue.record("Ambiguous search"); continue }
    }
    for phrase in ["Please abort the current action", "Stop whatever you're doing right now", "Don't do that, stop!"] {
        #expect(IntentRouter.route(phrase) == .stop)
    }
    var draft = Dictation(editor: UUID())
    #expect(draft.hear("Literal: command mode, switch tabs.") == .updated)
    #expect(draft.text == "command mode, switch tabs." && draft.active)
}

@Test func screenCanNameTheViewportForExplicitScrolling() {
    #expect(IntentRouter.route("Scroll up on the screen") == .direct([.scroll(.up)]))
    #expect(IntentRouter.route("Scroll this screen down") == .direct([.scroll(.down)]))
    #expect(IntentRouter.route("Read the screen") == .direct([.readWindow]))
    for request in ["Scroll the screen up or down", "Don't scroll down on this screen"] {
        if case .direct = IntentRouter.route(request) { Issue.record("Ambiguous viewport") }
    }
}

@Test func competingSearchDestinationsRequireClarification() {
    for phrase in ["Search for robotics on Reddit or on YouTube", "Find tea on Maps or in Spotify",
                   "Search for trains on GitHub and Reddit"] {
        guard case .clarify = IntentRouter.route(phrase) else { Issue.record("Competing destinations"); continue }
    }
    #expect(IntentRouter.route("Search for apple or pear") == .direct([.surface(.search), .type("apple or pear")]))
    #expect(IntentRouter.route("Cancel that task") == .stop)
    #expect(IntentRouter.route("Stop all actions") == .stop)
    #expect(IntentRouter.route("Reverse the previous scroll", previous: .scroll(.up)) == .followUp(.scroll(.down)))
    var draft = Dictation(editor: UUID())
    draft.change(to: "Sample.")
    #expect(draft.hear("Leave the post as a draft and switch to the next tab") == .command("switch to the next tab"))
    #expect(!draft.active && draft.text == "Sample.")
}

@Test func vagueTargetsNeverBecomeAppOrControlNames() {
    for phrase in ["Open that other one", "Go there instead", "Tap on the other one"] {
        guard case .clarify = IntentRouter.route(phrase) else { Issue.record("Guessed a target"); continue }
    }
    #expect(IntentRouter.route("Click the second one") == .choose(2))
    #expect(IntentRouter.route("Select the whole thing") == .direct([.shortcut(.selectAll)]))
    #expect(IntentRouter.route("Scroll right down to the bottom") == .direct([.navigate(.bottom)]))
    #expect(IntentRouter.route("How would I open a fresh tab?") == .plan)
}

@Test func literalNavigationWhileDictatingNeedsExplicitModeChange() {
    var draft = Dictation(editor: UUID())
    #expect(draft.hear("Go to the previous tab.") == .updated)
    #expect(draft.active && draft.text == "Go to the previous tab.")
    #expect(draft.hear("Start a new paragraph") == .updated)
    #expect(draft.hear("Undo my last change") == .updated)
    #expect(draft.text == "Go to the previous tab.")
    #expect(draft.hear("Leave dictation") == .paused)
    for phrase in ["Open the one on the left", "Click either one", "Launch the other one"] {
        guard case .clarify = IntentRouter.route(phrase) else { Issue.record("Guessed reference"); continue }
    }
}

@Test func pageSearchAndUnresolvedTargetsStayScoped() {
    #expect(IntentRouter.route("Search this page for delivery dates") == .direct([.navigate(.find), .type("delivery dates")]))
    #expect(IntentRouter.route("Open another tab") == .direct([.shortcut(.newTab)]))
    #expect(IntentRouter.route("Open up TextEdit now.") == .direct([.open("TextEdit")]))
    for phrase in ["Click whichever one looks right", "Open the other tab", "Click the one at the top"] {
        guard case .clarify = IntentRouter.route(phrase) else { Issue.record("Guessed destination"); continue }
    }
}

@Test func browserFindNeedsSpecificConsistentLabels() {
    #expect(TextFocus.isPageFind(role: "AXTextField", subrole: nil, labels: ["Find", "Find in page…"]))
    for labels in [[], ["Search tabs"], ["Search Google or type a URL"], ["Find", "Address bar"], ["Search"]] {
        #expect(!TextFocus.isPageFind(role: "AXSearchField", subrole: nil, labels: labels))
    }
    #expect(!TextFocus.isPageFind(role: "AXComboBox", subrole: nil, labels: ["Find"]))
    #expect(!TextFocus.isPageFind(role: "AXTextField", subrole: "AXSecureTextField", labels: ["Find"]))
}

@Test func incompleteReferencesDoNotBecomeLiteralTargets() {
    for phrase in ["Click the other result", "Open the one I meant", "Press one of those",
                   "Go to the same one as before"] {
        guard case .clarify = IntentRouter.route(phrase, spoken: true) else { Issue.record("Guessed destination"); continue }
    }
    #expect(IntentRouter.route("Launch Finder for me, thanks.") == .direct([.open("Finder")]))
    #expect(IntentRouter.route("Zoom in a little bit, please.") == .direct([.shortcut(.zoomIn)]))
}

@Test func spokenEditsAndLocalModifiersRespectMode() {
    var draft = Dictation(editor: UUID())
    #expect(draft.hear("First sentence. Second sentence.") == .updated)
    #expect(draft.hear("Delete my last sentence.") == .updated)
    #expect(draft.text == "First sentence.")
    #expect(draft.hear("literal Delete my last sentence.") == .updated)
    #expect(draft.text.hasSuffix("Delete my last sentence."))
    #expect(IntentRouter.route("Please paste right here.") == .direct([.shortcut(.paste)]))
    #expect(IntentRouter.route("Can you select everything on the page?") == .direct([.shortcut(.selectAll)]))
    #expect(IntentRouter.route("Zoom in just a little bit.") == .direct([.shortcut(.zoomIn)]))
    guard case .clarify = IntentRouter.route("Press the same one again.") else {
        Issue.record("Repetition requires a safe reference")
        return
    }
}

@Test func physicalArrowsStayDistinctFromQuotedControls() {
    #expect(IntentRouter.route("Tap the right arrow", spoken: true) == .direct([.key(.right)]))
    #expect(IntentRouter.route(#"Tap "Right arrow""#) == .direct([.press(#""Right arrow""#)]))
    #expect(IntentRouter.route("Hit the down arrow key") == .direct([.key(.down)]))
    #expect(IntentRouter.route("Bring Maps up") == .direct([.open("Maps")]))
    #expect(IntentRouter.route("Find pricing on the current page") == .direct([.navigate(.find), .type("pricing")]))
    for phrase in ["Click that other button", "Open the same thing as before", "Press this other link"] {
        guard case .clarify = IntentRouter.route(phrase) else { Issue.record("Guessed a reference"); continue }
    }
}
