import DiveSkyCore
import Testing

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
