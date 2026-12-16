import Foundation
import Testing
@testable import DiveSkyCore

private func replacing(_ target: LanguageCatalog.File, with json: String) throws -> LanguageCatalog {
    try LanguageCatalog { file in
        if file == target { return Data(json.utf8) }
        return try file.read()
    }
}

@Test func embeddedLanguageCatalogLoads() throws {
    let catalog = try LanguageCatalog()
    #expect(catalog.labels.count == SurfaceIntent.allCases.count)
    #expect(catalog.shortcuts["new tab"] == .shortcut(.newTab))
    #expect(catalog.scoped["spotify home"] == .musicHome)
    #expect(catalog.repairs["spot if i"] == "Spotify")
    #expect(catalog.edits["undo that"] == .undo)
    #expect(catalog.replies["same again"]?.resolve(.tab(next: true)) == .navigate(.nextTab))
    #expect(IntentRouter.route("Open the search bar") == .direct([.surface(.search)]))
    #expect(IntentRouter.route("Open the find bar") == .direct([.navigate(.find)]))
    #expect(IntentRouter.route("вперёд") == IntentRouter.route("вперед"))
    #expect(IntentRouter.route("Otwórz nową kartę") == .direct([.shortcut(.newTab)]))
}

@Test func catalogExtensionUsesOnlyWholePhrases() throws {
    let catalog = try replacing(.patterns, with: #"""
        {"groups":{"verb":"display|bring up"},
         "rules":[{"action":"inspect","slots":["$verb","|the","available widgets"]}]}
        """#)
    let rule = try #require(catalog.patterns["bring"]?.first)
    #expect(rule.action == .inspect)
    #expect(rule.matches("bring up the available widgets".split(separator: " ")[...]))
    #expect(rule.matches("display available widgets".split(separator: " ")[...]))
    #expect(!rule.matches("display available widgets and send".split(separator: " ")[...]))
}

@Test func catalogRejectsInvalidOrUnscopedEntries() {
    for json in [
        #"{"groups":{},"rules":[{"action":"press","slots":["submit"]}]}"#,
        #"{"groups":{},"rules":[{"action":"inspect","slots":["$unknown"]}]}"#,
        #"{"groups":{},"rules":[{"action":"inspect","slots":[]}]}"#,
        #"{"groups":{},"rules":[{"action":"inspect","slots":["|optional"]}]}"#,
        #"{"groups":{},"rules":[{"action":"inspect","slots":["x"]},{"action":"readWindow","slots":["x"]}]}"#
    ] {
        #expect(throws: LanguageCatalog.Invalid.self) { try replacing(.patterns, with: json) }
    }
    #expect(throws: LanguageCatalog.Invalid.self) {
        try replacing(.phrases, with: #"""
            {"common":{"inspect":["вперёд"],"readWindow":["вперед"]},"shortcuts":{},"surfacePhrases":{},"scoped":{}}
            """#)
    }
    #expect(throws: LanguageCatalog.Invalid.self) {
        try replacing(.patterns, with: #"{"groups":{},"rules":[{"action":"inspect","slots":["copy"]}]}"#)
    }
    #expect(throws: LanguageCatalog.Invalid.self) {
        try replacing(.navigation, with: #"{"features":{"scroll":["move down"]},"replies":{}}"#)
    }
    #expect(throws: LanguageCatalog.Invalid.self) {
        try replacing(.speech, with: #"{"shared":[],"hints":{"en":["stop"]},"repairs":{}}"#)
    }
    for file in LanguageCatalog.File.allCases {
        #expect(throws: LanguageCatalog.Invalid.self) { try replacing(file, with: "{") }
    }
}
