import Foundation
import DiveSkyCore
import Testing

@Test func directCommandsPreserveTextAndSupportRussian() {
    #expect(CommandParser.parse("  Напечатай Привет, Mac!  ") == .type("Привет, Mac!"))
    #expect(CommandParser.parse("type a\nb") == .type("a\nb"))
    #expect(CommandParser.parse("открой Preview") == .open("Preview"))
    #expect(CommandParser.parse("new document") == .key(.newDocument))
    #expect(CommandParser.parse("press shortcut") == nil)
    #expect(CommandParser.parse("click") == nil)
}

@Test func exactTargetsWinAndAmbiguityRequiresSelection() {
    let open = Control(id: 1, role: "AXButton", name: "Open")
    let openFile = Control(id: 2, role: "AXButton", name: "Open File")
    let disabled = Control(id: 3, role: "AXButton", name: "Open", enabled: false)
    #expect(ControlMatcher.match("  OPEN ", among: [open, openFile, disabled]) == .found(open))
    #expect(ControlMatcher.match("Op", among: [open, openFile]) == .ambiguous([open, openFile]))
    #expect(ControlMatcher.match("#2", among: [open, openFile]) == .found(openFile))
    #expect(ControlMatcher.match("#3", among: [disabled]) == .missing)
}

@Test func modelMutationRequiresReview() {
    #expect(ActionReview.needsApproval(.press("Continue"), planned: true))
    #expect(ActionReview.needsApproval(.type("Sample"), planned: true))
    #expect(ActionReview.needsApproval(.key(.enter), planned: true))
    #expect(!ActionReview.needsApproval(.inspect, planned: true))
    #expect(!ActionReview.needsApproval(.press("Continue"), planned: false))
}

@Test func percentilesUseNearestRank() {
    #expect(Timing.percentile(0.95, [5, 2, 1, 4, 3]) == 5)
    #expect(Timing.percentile(0.50, [3, 1, 2]) == 2)
    #expect(Timing.percentile(0.95, []) == nil)
}

@Test func spokenDirectionalCommandsAreBoundedAndExact() {
    #expect(CommandParser.directions("Go left, up twice, then right.") ==
        [.key(.left), .key(.up), .key(.up), .key(.right)])
    #expect(CommandParser.directions("Go to the right") == [.key(.right)])
    #expect(CommandParser.directions("вверх, затем влево дважды") == [.key(.up), .key(.left), .key(.left)])
    #expect(CommandParser.directions("left or right") == nil)
    #expect(CommandParser.directions("scroll the list down") == nil)
    #expect(CommandParser.directions("up four times then right four times then down four times then left") == nil)
}

@Test func websiteCommandsRequireAnHTTPAddress() {
    #expect(CommandParser.parse("open play2048.co") == .visit(URL(string: "https://play2048.co")!))
    #expect(CommandParser.parse("go to example dot com") == .visit(URL(string: "https://example.com")!))
    #expect(CommandParser.parse("go to file:///etc/hosts") == nil)
    #expect(CommandParser.parse("go to https://name@sample.example") == nil)
    #expect(CommandParser.parse("Open TextEdit") == .open("TextEdit"))
    #expect(CommandParser.parse("click text Continue") == .pressText("Continue"))
}

@Test func voiceTurnWaitsForSilenceAndTextStability() {
    let now = ContinuousClock().now
    var voice = VoiceTurn()
    #expect(!voice.isReady(at: now + .seconds(2), lastSound: now))
    voice.update("left", at: now)
    #expect(!voice.isReady(at: now + .milliseconds(300), lastSound: now))
    voice.update("left then", at: now + .milliseconds(470))
    #expect(!voice.isReady(at: now + .milliseconds(550), lastSound: now))
    #expect(voice.isReady(at: now + .milliseconds(700), lastSound: now))
    #expect(VoiceTurn.isStop("СТОП!"))
    #expect(!VoiceTurn.isStop("type stop"))
}

@Test func unpunctuatedVoiceSequencesAreExact() {
    let moves: [Action] = [.key(.right), .key(.down), .key(.left), .key(.up)]
    for phrase in ["Right down left up", "Right. Down. Left and up!", "вправо вниз влево и вверх",
                   "Go right, then down left and then up", "right arrow down arrow left arrow up arrow"] {
        #expect(CommandParser.actions(phrase, spoken: true) == moves)
    }
    for phrase in ["right now", "left or right", "the right one", "down and", "left then delete", "and up", "go"] {
        #expect(CommandParser.actions(phrase, spoken: true) == nil)
    }
    #expect(CommandParser.actions("Open 20 48.", spoken: true) == [.visit(URL(string: "https://play2048.co")!)])
}

@Test func workflowKeepsDictationLiteralAndRejectsPartialPlans() {
    #expect(CommandParser.actions("Open TextEdit, then new document then type Ready then stop!") ==
            [.open("TextEdit"), .key(.newDocument), .type("Ready then stop!")])
    #expect(CommandParser.actions("Напечатай раз затем два!", spoken: true) == [.type("раз затем два!")])
    #expect(CommandParser.actions("new document then unknown") == nil)
    #expect(CommandParser.actions("press tab then open Safari") == nil)
    #expect(CommandParser.actions(String(repeating: "press tab then ", count: 12) + "type Hi") == nil)
}

@Test func repairOnlyCompleteSpokenSequences() {
    #expect(CommandParser.actions("Write down left up", spoken: true) == [.key(.right), .key(.down), .key(.left), .key(.up)])
    #expect(CommandParser.actions("Move down then left end up then right", spoken: true) ==
            [.key(.down), .key(.left), .key(.up), .key(.right)])
    #expect(CommandParser.actions("Write down left up") == nil)
    #expect(CommandParser.actions("Write down my address", spoken: true) == nil)
    #expect(CommandParser.actions("type write down left up", spoken: true) == [.type("write down left up")])
    #expect(CommandParser.actions("Write", spoken: true) == nil)
}

@Test func onlyCompleteMovementGetsFasterEndpoint() {
    let now = ContinuousClock().now
    var turn = VoiceTurn()
    turn.update("move down", at: now)
    #expect(turn.isReady(at: now + .milliseconds(350), lastSound: now))
    turn.update("move down then", at: now)
    #expect(!turn.isReady(at: now + .milliseconds(350), lastSound: now))
}

@Test func addressedVoiceFiltersUnrelatedSpeechAndKeepsStopAvailable() {
    #expect(VoiceTurn.command("move down", requireAddress: true) == nil)
    #expect(VoiceTurn.command("my computer move left", requireAddress: true) == nil)
    #expect(VoiceTurn.command("computerized down", requireAddress: true) == nil)
    #expect(VoiceTurn.command("Computer, type Hi!", requireAddress: true) == "type Hi!")
    #expect(VoiceTurn.command("Компьютер вправо", requireAddress: true) == "вправо")
    #expect(VoiceTurn.command("stop", requireAddress: true) == "stop")
    #expect(VoiceTurn.command("move down", requireAddress: false) == "move down")
}

@Test func classifyQuestionsBeforeExecutingModelProposals() {
    #expect(CommandParser.readOnly("What site is this"))
    #expect(CommandParser.readOnly("Опиши страницу"))
    #expect(CommandParser.readOnly("Can you identify this?"))
    #expect(!CommandParser.readOnly("Choose the first tab"))
}

@Test func detectedSpeechDoesNotOverrideAnUnfinishedCommand() {
    let now = ContinuousClock.now
    for partial in ["Open Finder and then", "Scroll down, actually…", "Computer,"] {
        var turn = VoiceTurn()
        turn.update(partial, at: now)
        #expect(!turn.isReady(at: now + .milliseconds(500), lastSound: now, heardSpeech: true))
        #expect(turn.isReady(at: now + .milliseconds(670), lastSound: now, heardSpeech: true))
    }
}
