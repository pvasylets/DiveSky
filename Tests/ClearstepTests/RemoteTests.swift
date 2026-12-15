import Foundation
import ClearstepCore
import Testing
@testable import Clearstep

@Test func requestScopesCredentialsAndImagesToOneProvider() throws {
    for provider in [PlannerBackend.openAI, .anthropic] {
        let request = try RemotePlanner.request(provider: provider, model: "test-model", key: "dummy-test",
                                                instructions: "Test", input: "Synthetic command", image: nil)
        let data = try #require(request.httpBody)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("dummy-test"))
        #expect(!text.contains("image/jpeg"))
        #expect(!text.contains("drag"))
        if provider == .openAI {
            #expect(request.url?.host == "api.openai.com")
            #expect(request.value(forHTTPHeaderField: "x-api-key") == nil)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer dummy-test")
            let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(body["store"] as? Bool == false)
        } else {
            #expect(request.url?.host == "api.anthropic.com")
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "dummy-test")
            #expect(text.contains("output_config"))
        }
        let vision = try RemotePlanner.request(provider: provider, model: "test", key: "dummy-test",
                                               instructions: "Test", input: "Synthetic", image: "YQ==")
        let payload = String(decoding: try #require(vision.httpBody), as: UTF8.self)
        #expect(payload.contains("drag"))
        #expect(payload.contains("YQ=="))
    }
}

@Test func decodeOnlyCompleteProviderResults() throws {
    let reply = #"{"operation":"answer","argument":"blue"}"#
    let openAI: [String: Any] = ["status": "completed", "output": [
        ["type": "message", "content": [["type": "output_text", "text": reply]]]
    ]]
    let anthropic: [String: Any] = ["stop_reason": "end_turn", "content": [["type": "text", "text": reply]]]
    for (provider, response) in [(PlannerBackend.openAI, openAI), (.anthropic, anthropic)] {
        let bytes = try JSONSerialization.data(withJSONObject: response)
        #expect(try RemotePlanner.decode(bytes, provider: provider).argument == "blue")
        #expect(throws: DesktopError.self) {
            _ = try RemotePlanner.decode(Data(#"{"status":"incomplete"}"#.utf8), provider: provider)
        }
    }
}

@Test func reviewedGesturesAreBounded() throws {
    let drag = try #require(Gesture(operation: "drag", argument: "10,20,900,740"))
    #expect(ActionReview.needsApproval(.gesture(drag), planned: true))
    #expect(Gesture(operation: "rotate", argument: "300,250,650,450") != nil)
    #expect(Gesture(operation: "zoom", argument: "200,300,-2")?.steps == -2)
    #expect(Gesture(operation: "zoom", argument: "200,300,6") == nil)
    #expect(Gesture(operation: "rotate", argument: "300,250,1100,450") == nil)
    #expect(Gesture(operation: "drag", argument: "1,,3,4") == nil)
}

@Test func namedWebsitesResolveToPublicHTTPSHosts() {
    for (query, host) in [("GitHub", "github.com"), ("X", "x.com"), ("Instagram", "www.instagram.com"),
                          ("LinkedIn", "www.linkedin.com")] {
        guard case .visit(let url) = CommandParser.parse("Open " + query) else {
            Issue.record("Website did not resolve")
            continue
        }
        #expect(url.scheme == "https")
        #expect(url.host == host)
    }
}
