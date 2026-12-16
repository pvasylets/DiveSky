import DiveSkyCore
import Testing
@testable import DiveSky

@MainActor
@Test func cancellingAReviewReleasesTheWaiterAndAllowsANewReview() async throws {
    let gate = ReviewGate()
    let first = Task { try await gate.wait() }
    while !gate.isWaiting { await Task.yield() }
    first.cancel()
    await #expect(throws: CancellationError.self) { _ = try await first.value }
    #expect(!gate.isWaiting)
    let next = Task { try await gate.wait() }
    while !gate.isWaiting { await Task.yield() }
    gate.respond(true)
    gate.respond(false)
    #expect(try await next.value)
    #expect(!gate.isWaiting)
}

@MainActor
@Test func stopBeforeReviewDoesNotLeaveAContinuation() async {
    let gate = ReviewGate()
    let task = Task { try await gate.wait() }
    task.cancel()
    await #expect(throws: CancellationError.self) { _ = try await task.value }
    #expect(!gate.isWaiting)
}

@Test func planLimitReadOnlyAndInsertionAreIndependentOfProvider() throws {
    var plan = PlanProgress()
    #expect(throws: DesktopError.self) { try plan.validate(.key(.enter), description: "Return", readOnly: true) }
    #expect(throws: DesktopError.self) { try plan.validate(.open("Mail"), description: "Mail", readOnly: false) }
    plan.record(.press("#1"), description: "New")
    #expect(throws: DesktopError.self) { try plan.validate(.press("#2"), description: "New", readOnly: false) }
    plan.record(.type("sample"), description: "Type 6 characters")
    #expect(plan.inserted && !plan.canContinue)
    #expect(throws: DesktopError.self) { try plan.validate(.key(.enter), description: "Return", readOnly: false) }
    var bounded = PlanProgress()
    for i in 1...8 {
        try bounded.validate(.press("#\(i)"), description: "Step \(i)", readOnly: false)
        bounded.record(.press("#\(i)"), description: "Step \(i)")
    }
    #expect(!bounded.canContinue)
    #expect(throws: DesktopError.self) { try bounded.validate(.scroll(.up), description: "More", readOnly: false) }
}
