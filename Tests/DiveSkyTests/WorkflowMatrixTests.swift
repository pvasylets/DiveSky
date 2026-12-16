import Foundation
import Testing
import DiveSkyCore

// Route expectations only. No app is opened and no screen change is inferred.
private typealias Turn = (String, Action)

@Test func isolatedDestinationMatrix() throws {
    let inspect: Turn = ("Show controls", .inspect)
    let read: Turn = ("Read the window", .readWindow)
    let down: Turn = ("Scroll down 180 pixels", .scrollBy(.down, .pixels(180)))
    let up: Turn = ("Scroll up a little", .scrollBy(.up, .small))
    let top: Turn = ("Go to top", .navigate(.top))
    let next: Turn = ("Next tab", .navigate(.nextTab))
    let post: Turn = ("Start a post", .surface(.compose))
    let search: Turn = ("Focus search", .surface(.search))
    let dictate: Turn = ("Start dictation", .surface(.dictate))
    let new: Turn = ("New document", .key(.newDocument))
    let profile: Turn = ("Show profile", .surface(.profile))
    let saved: Turn = ("Show saved items", .surface(.saved))
    let websites: [(String, String, [[Turn]])] = [
        ("X", "x.com/home", [[down, up, top, post], [profile, saved, down, next], [inspect, down, top, search]]),
        ("LinkedIn", "www.linkedin.com/feed/", [[down, up, read, post], [profile, down, top, next], [inspect, read, top, search]]),
        ("Instagram", "www.instagram.com", [[profile, down, up, search], [("Explore", .surface(.explore)), down, top, post]]),
        ("GitHub", "github.com", [[inspect, read, down, search], [down, up, top, next]]),
        ("Reddit", "www.reddit.com", [[down, up, top, search], [inspect, read, down, post]]),
        ("YouTube", "www.youtube.com", [[down, up, top, search], [inspect, ("Play music", .surface(.play)), ("Pause music", .surface(.pause)), next]]),
        ("Google Docs", "docs.google.com/document/", [[inspect, down, top, next]]),
        ("Play 2048", "play2048.co", [[("Move up", .key(.up)), ("Move left", .key(.left)), ("Move down", .key(.down)), ("Move right", .key(.right))]])
    ]
    var flows = [[Turn]]()
    for (name, address, sequences) in websites {
        let url = try #require(URL(string: "https://" + address))
        for steps in sequences { flows.append([("Open " + name, .visit(url))] + steps) }
    }
    for host in ["docs.swift.org", "developer.mozilla.org", "en.wikipedia.org", "openstreetmap.org", "cookbook.openai.com"] {
        let url = try #require(URL(string: "https://" + host))
        flows.append([("Open " + host, .visit(url)), down, up, top, next])
    }
    let apps: [(String, [Turn])] = [
        ("Spotify", [inspect, ("Show my library", .surface(.library)), read, search]),
        ("Spotify", [("Play music", .surface(.play)), ("Next song", .surface(.nextTrack)), ("Previous song", .surface(.previousTrack)), ("Pause music", .surface(.pause))]),
        ("Calendar", [inspect, read, down, up]),
        ("Maps", [inspect, ("Zoom in on the map", .surface(.zoomIn)), ("Zoom out on the map", .surface(.zoomOut)), search]),
        ("Finder", [inspect, down, up, read]),
        ("TextEdit", [new, inspect, read, dictate]),
        ("Notes", [new, inspect, read, dictate]),
        ("Mail", [inspect, read, down, up]),
        ("TextEdit", [new, ("Type Sample", .type("Sample")), ("Select all", .shortcut(.selectAll)), ("Bold", .shortcut(.bold))])
    ]
    for (name, steps) in apps { flows.append([("Open " + name, .open(name))] + steps) }
    #expect(flows.count == 30)
    for flow in flows {
        for (phrase, action) in flow {
            #expect(IntentRouter.route(phrase, spoken: true) == .direct([action]))
        }
    }
}

@Test func socialDraftAcrossTenConnectedTurns() throws {
    for browser in ["Safari", "Chrome", "Opera Air"] {
        for (site, address) in [("X", "x.com/home"), ("LinkedIn", "www.linkedin.com/feed/")] {
            let url = try #require(URL(string: "https://" + address))
            #expect(IntentRouter.route("Open \(browser) then go to \(site)") == .direct([.open(browser), .visit(url)]))
            let scroll = Action.scrollBy(.down, .pixels(180))
            #expect(IntentRouter.route("Scroll down 180 pixels") == .direct([scroll]))
            #expect(IntentRouter.route("Just a little farther", previous: FollowUp(scroll)) == .followUp(.scrollBy(.down, .small)))
            #expect(IntentRouter.route("Stop scrolling") == .stop)
            #expect(IntentRouter.route("Start a post") == .direct([.surface(.compose)]))
            var draft = Dictation(editor: UUID())
            #expect(draft.hear("The ferry is here. Time to board.") == .updated)
            #expect(draft.hear("New paragraph") == .updated)
            #expect(draft.hear("Literal: Press Send.") == .updated)
            guard case .revise = draft.hear("Make it friendlier") else { Issue.record("Missing revision request"); continue }
            // Deterministic revision fixture. No inference or desktop input.
            draft.change(to: "Hello! Let's board.\n\nPress Send.", revision: true)
            #expect(draft.hear("Restore the opening sentence") == .updated)
            #expect(draft.hear("Leave that as a draft and switch to the next tab") == .command("switch to the next tab"))
            #expect(!draft.active && draft.text == "The ferry is here. Let's board.\n\nPress Send.")
        }
    }
}
