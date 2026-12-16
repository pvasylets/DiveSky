import DiveSkyCore
import Testing
@testable import DiveSky
import Foundation

private let button = Control(id: 1, role: "AXButton", name: "Open")
private let link = Control(id: 2, role: "AXLink", name: "Open")
private let field = Control(id: 3, role: "AXTextField", name: "Open")

@Test func explicitRolesDisambiguateEqualLabels() {
    let controls = [button, link, field]
    #expect(ControlQuery("Open").resolve(among: controls) == .ambiguous(controls))
    for (phrase, expected) in [
        ("Click on the button labeled “Open”", button), ("Could you tap the link Open?", link),
        ("Кликни на кнопку «Open»", button), ("Нажми на ссылку Open", link),
        ("Пожалуйста, нажми на поле Open", field), ("Click on the field called Open", field),
    ] {
        guard case .direct(let actions) = IntentRouter.route(phrase),
              case .press(let raw) = actions.first else {
            Issue.record("Missing click for \(phrase)")
            continue
        }
        let query = ControlQuery(raw)
        #expect(query.resolve(among: controls) == .found(expected))
        #expect(!query.requiresReview(expected))
    }
    #expect(ControlQuery("the button Open").resolve(among: [link]) == .missing)
    #expect(ControlQuery("the button #1").isReference)
    #expect(!ControlQuery("#hashtag").isReference)
    #expect(ControlQuery("#2").resolve(among: controls) == .found(link))
    #expect(ControlQuery("link #1").resolve(among: controls) == .missing)
}

@Test func partialLabelsStillRequireReview() {
    let control = Control(id: 7, role: "AXButton", name: "Don't Save")
    #expect(ControlQuery("the button Save").requiresReview(control))
    #expect(ControlQuery("Save").requiresReview(control))
    #expect(!ControlQuery("#7").requiresReview(control))
    for phrase in ["click the link", "click on it", "нажми на кнопку", "кликни на ссылку"] {
        guard case .clarify = IntentRouter.route(phrase) else {
            Issue.record("Missing clarification for \(phrase)")
            continue
        }
    }
}

@Test func namedRolesWorkBeforeOrAfterAQuotedLabel() {
    let targets = [
        ("Click on the \"Review draft\" button.", "AXButton", "Review draft"),
        ("Select the tab 'Files'", "AXTab", "Files"),
        ("Choose the “Allow” option", "AXMenuItem", "Allow"),
        ("Click the 'Search' text box", "AXTextField", "Search"),
        ("Focus the field named “Search”", "AXTextField", "Search"),
        ("Click text field \"Search\"", "AXTextField", "Search"),
        ("Click the “Sam's files” tab", "AXTab", "Sam's files"),
        ("Click the \"Save and then close\" button", "AXButton", "Save and then close"),
    ]
    for (phrase, role, name) in targets {
        let expected = Control(id: 1, role: role, name: name)
        let other = Control(id: 2, role: "AXLink", name: name)
        guard case .direct(let actions) = IntentRouter.route(phrase),
              actions.count == 1, case .press(let raw) = actions.first else {
            Issue.record("Expected an Accessibility control for \(phrase)")
            continue
        }
        let query = ControlQuery(raw)
        #expect(query.resolve(among: [other, expected]) == .found(expected))
        #expect(query.resolve(among: [other]) == .missing)
        #expect(query.resolve(among: [Control(id: 3, role: role, name: name + " all")]) == .missing)
    }
    #expect(IntentRouter.route("Click text Continue") == .direct([.pressText("Continue")]))
    #expect(IntentRouter.route("Type Click the “Submit” button") == .direct([.type("Click the “Submit” button")]))
}

@Test func appAndWebsiteTargetsRemainDistinct() {
    #expect(IntentRouter.route("Launch the Safari application") == .direct([.open("Safari")]))
    #expect(IntentRouter.route("Open the GitHub app.") == .direct([.open("GitHub")]))
    #expect(IntentRouter.route("Open the Visual Studio Code app") == .direct([.open("Visual Studio Code")]))
    #expect(IntentRouter.route("Open GitHub") == .direct([.visit(URL(string: "https://github.com")!)]))
    #expect(IntentRouter.route("Go back to the previous screen") == .direct([.key(.goBack)]))
    #expect(IntentRouter.route("Go back to the storefront website") == .plan)
    if case .direct = IntentRouter.route("Click the \"OK\" button then type name") {
        Issue.record("Clicking a control cannot establish a trusted typing target")
    }
}


@Test func aFailedFieldRequestCannotAcceptThePreviousEditor() {
    let start = ContinuousClock.now
    var request = FieldRequest<Int>(pid: 91, now: start)
    #expect(request.protects(91, at: start + .seconds(1)))
    #expect(!request.protects(92, at: start + .seconds(1)))
    #expect(!request.protects(91, at: start + .seconds(30)))
    #expect(!request.matches(nil))
    #expect(!request.matches(1))
    request.verified = 2
    #expect(!request.matches(1))
    #expect(request.matches(2))
}
