import DiveSkyCore
import Foundation
import Testing
@testable import DiveSky

private struct Example: Sendable, CustomTestStringConvertible {
    let phrase: String
    let expected: [Action]
    var testDescription: String { phrase }

    static func group(_ phrases: [String], _ expected: Action...) -> [Self] {
        phrases.map { Self(phrase: $0, expected: expected) }
    }
}

private let examples: [Example] = [
    Example.group(["Can you open GitHub?", "перейди на гитхаб", "открой GitHub", "Open up Git Hub"],
           .visit(URL(string: "https://github.com")!)),
    Example.group(["Take me to X", "перейди в твиттер", "покажи твиттер", "Open Twitter please"],
           .visit(URL(string: "https://x.com/home")!)),
    Example.group(["покажи инстаграм", "open Instagram", "go to Instagram please", "открой инстаграм"],
           .visit(URL(string: "https://www.instagram.com")!)),
    Example.group(["go to LinkedIn", "открой LinkedIn", "open linked in", "перейди на линкедин"],
           .visit(URL(string: "https://www.linkedin.com/feed/")!)),
    Example.group(["Show me the latest release for DiveSky", "открой последний релиз DiveSky на GitHub"],
           .visit(URL(string: "https://github.com/pvasylets/DiveSky/releases/latest")!)),
    Example.group(["open release v0.1.1 for DiveSky", "открой релиз v0.1.1 DiveSky"],
                  .visit(URL(string: "https://github.com/pvasylets/DiveSky/releases/tag/v0.1.1")!)),
    Example.group(["show releases for org/tool-kit"], .visit(URL(string: "https://github.com/org/tool-kit/releases")!)),
    Example.group(["Could you launch Calendar?", "open my Calendar", "switch to Calendar"], .open("Calendar")),
    Example.group(["Открой календарь", "покажи мне календарь"], .open("календарь")),
    Example.group(["Please start Spotify", "Launch Spotify"], .open("Spotify")),
    Example.group(["Open Spotify then search", "Open Spotify search", "открой поиск в Spotify"],
           .open("Spotify"), .navigate(.musicSearch)),
    Example.group(["Show next week", "покажи следующую неделю", "take me to next week in my calendar"],
           .open("Calendar"), .navigate(.week), .navigate(.today), .navigate(.nextPeriod)),
    Example.group(["Show me last month", "покажи прошлый месяц"],
           .open("Calendar"), .navigate(.month), .navigate(.today), .navigate(.previousPeriod)),
    Example.group(["tomorrow", "покажи завтра"], .open("Calendar"), .navigate(.day), .navigate(.today), .navigate(.nextPeriod)),
    Example.group(["back to today", "вернись к сегодняшнему дню"], .open("Calendar"), .navigate(.today)),
    Example.group(["scroll down", "scroll the feed down", "show more posts", "пролистай ленту вниз",
            "покажи ещё пару постов", "дай посмотреть, что ниже в ленте"], .scroll(.down)),
    Example.group(["scroll up", "пролистай страницу вверх"], .scroll(.up)),
    Example.group(["покажи чуть ниже", "scroll down a bit"], .scrollBy(.down, .small)),
    Example.group(["please scroll up a little", "чуть выше"], .scrollBy(.up, .small)),
    Example.group(["go to the top", "вернись к началу", "наверх", "back to the top of the feed"], .navigate(.top)),
    Example.group(["go to the bottom", "в самый низ", "пролистай до конца страницы"], .navigate(.bottom)),
    Example.group(["show the controls", "покажи кнопки", "покажи элементы"], .inspect),
    Example.group(["read this window", "прочитай экран", "прочти окно", "Прочти, что на экране"], .readWindow),
    Example.group(["open search", "поиск по странице", "find on page"], .navigate(.find)),
    Example.group(["Next tab", "Переключись на следующую вкладку"], .navigate(.nextTab)),
    Example.group(["go forward", "вперёд"], .navigate(.forward)),
    Example.group(["go back", "вернись назад"], .key(.goBack)),
    Example.group(["Scroll down and then back", "пролистай вниз, а потом обратно"], .scroll(.down), .scroll(.up)),
    Example.group(["Открой календарь, затем покажи завтра"], .open("календарь"), .navigate(.day), .navigate(.today), .navigate(.nextPeriod)),
    Example.group(["Please type A then B!", "Введи A then B!"], .type("A then B!")),
].flatMap { $0 }

@Test(arguments: examples)
private func naturalPhrases(_ example: Example) {
    for spoken in [false, true] {
        #expect(IntentRouter.route(example.phrase, spoken: spoken) == .direct(example.expected))
    }
}

@Test func incompleteRequestsNeverExecuteAPrefix() {
    for text in ["don't click Save", "не открывай Instagram", "click Delete or Cancel", "влево или вправо",
                 "go back then delete all", "open Spotify then open Calendar", "open X then type private",
                 "click OK then stop", "go to https://name@sample.example", "open file:///tmp/x",
                 "scroll down then launch Safari", "open github then click next", "again", "обратно"] {
        guard case .clarify = IntentRouter.route(text) else {
            Issue.record("Expected clarification for \(text)")
            continue
        }
    }
    #expect(IntentRouter.route("type don't click then stop.") == .direct([.type("don't click then stop.")]))
    #expect(IntentRouter.route("where is search?") == .plan)
    #expect(IntentRouter.route("стоп!") == .stop)
}

@Test func appScopeAndFollowUps() throws {
    #expect(IntentRouter.route("открой поиск", bundle: "com.spotify.client") == .direct([.navigate(.musicSearch)]))
    #expect(IntentRouter.route("next week", bundle: "com.apple.iCal") == .direct([.navigate(.week), .navigate(.today), .navigate(.nextPeriod)]))
    #expect(IntentRouter.route("а теперь обратно", previous: .scroll(.down)) == .followUp(.scroll(.up)))
    #expect(IntentRouter.route("again", previous: .period(next: true)) == .followUp(.navigate(.nextPeriod)))
    #expect(FollowUp(.type("draft")) == nil)
    #expect(FollowUp(.press("Delete")) == nil)
    #expect(throws: DesktopError.self) { _ = try Navigation.today.shortcut(in: "com.apple.Safari") }
    #expect(throws: DesktopError.self) { _ = try Navigation.musicSearch.shortcut(in: "com.apple.iCal") }
    #expect(ActionReview.needsApproval(.scroll(.down), planned: true))
}

@MainActor
@Test func activationIsLimitedToTheStartOrExplicitApproval() {
    #expect(AppLauncher.canActivate(foreground: 1, origin: 2, console: 1, target: 2))
    #expect(!AppLauncher.canActivate(foreground: 3, origin: 1, console: 1, target: 2))
    #expect(!AppLauncher.canActivate(foreground: 1, origin: nil, console: 1, target: 2))
    #expect(AppLauncher.canActivate(foreground: 2, origin: nil, console: 1, target: 2))
}

@Test func composingAndDictatingUseSeparatePaths() {
    for request in ["Draft a reply. Do not send.", "Could you write a short note?",
                    "Напиши приветствие, но не отправляй", "Составь письмо, затем нажми Enter"] {
        #expect(IntentRouter.isDraft(request))
        #expect(IntentRouter.route(request) == .plan)
    }
    #expect(!IntentRouter.isDraft("type Write a short note"))
    #expect(IntentRouter.route("type Write a short note") == .direct([.type("Write a short note")]))
}

@Test func readOnlyQuestionsMayIncludeNegativeConstraints() {
    for question in ["What is visible? Do not quote private text.", "Какие кнопки видны, не нажимай их"] {
        #expect(IntentRouter.route(question) == .plan)
        #expect(CommandParser.readOnly(question))
    }
    for phrase in ["Please stop!", "Остановись, пожалуйста", "cancel that"] {
        #expect(VoiceTurn.command(phrase, requireAddress: true) == phrase)
        #expect(IntentRouter.route(phrase) == .stop)
    }
}

@Test func pageSearchPreservesTheLiteralTermAndNeverSubmits() {
    for phrase in ["Найди на этой странице «DiveSky»", "Could you find DiveSky on this page",
                   "Find in this window: DiveSky", "найди в окне DiveSky"] {
        #expect(IntentRouter.route(phrase) == .direct([.navigate(.find), .type("DiveSky")]))
    }
    #expect(IntentRouter.route("Find on this page: Then press enter") ==
            .direct([.navigate(.find), .type("Then press enter")]))
    #expect(IntentRouter.route("Найди на странице раз затем два") ==
            .direct([.navigate(.find), .type("раз затем два")]))
    #expect(IntentRouter.route("Find on page") == .direct([.navigate(.find)]))
    #expect(IntentRouter.route("type Find on this page: black") == .direct([.type("Find on this page: black")]))
}
