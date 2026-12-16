import DiveSkyCore
import Testing
@testable import DiveSky

@Test func ordinalsAreWholeRepliesOnly() {
    for phrase in ["вторую", "Выбери второй вариант", "the second one", "Pick the second option",
                   "Можно вторую, пожалуйста?", "Number 2", "вариант 2"] {
        #expect(IntentRouter.route(phrase) == .choose(2))
        #expect(IntentRouter.route(phrase, spoken: true) == .choose(2))
    }
    #expect(IntentRouter.route("the first one") == .choose(1))
    #expect(IntentRouter.route("третье") == .choose(3))
    #expect(IntentRouter.route("четвёртую") == .choose(4))
    #expect(IntentRouter.route("fifth") == .choose(5))
    #expect(IntentRouter.route("sixth") == .choose(6))
    #expect(IntentRouter.route("type the second one") == .direct([.type("the second one")]))
    for phrase in ["не вторую", "the second one then type hello", "second or first", "the secondary one"] {
        if case .choose = IntentRouter.route(phrase) { Issue.record("Unexpected choice for \(phrase)") }
    }
}

@Test func choicesUseDisplayedOrderAndExpireWithTheTarget() {
    let a = Control(id: 12, role: "AXButton", name: "Review calendar")
    let b = Control(id: 19, role: "AXButton", name: "Review draft")
    let time = ContinuousClock.now
    let list = CommandContext(.choices([a, b]), pid: 43, now: time)
    #expect(list.navigation == nil)
    #expect(list.prompt?.contains("2. Button · Review draft") == true)
    #expect(list.choice(1) == a)
    #expect(list.choice(2) == b)
    #expect(list.choice(0) == nil)
    #expect(list.choice(19) == nil)
    #expect(list.valid(for: 43, at: time + .seconds(29)))
    #expect(!list.valid(for: 43, at: time + .seconds(30)))
    #expect(!list.valid(for: 44, at: time))
    #expect(!list.valid(for: nil, at: time))
    let previous = CommandContext(.navigation(.scroll(.down)), pid: 43)
    #expect(previous.choice(1) == nil)
    #expect(previous.prompt == nil)
}
