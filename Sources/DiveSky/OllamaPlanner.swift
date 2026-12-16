import Foundation

final class NoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct PlannerReply: Decodable {
    let operation: String
    let argument: String

    static func schema(vision: Bool) -> [String: Any] {
        var operations = ["click", "type", "key", "scroll", "done", "answer", "ask"]
        if vision { operations += ["point", "drag", "rotate", "zoom"] }
        return [
            "type": "object",
            "required": ["operation", "argument"],
            "additionalProperties": false,
            "properties": [
                "operation": ["type": "string", "enum": operations],
                "argument": ["type": "string"],
            ],
        ]
    }
}

enum OllamaPlanner {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 75
        return URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
    }()

    static func propose(model: String, instructions: String, input: String, image: String?, drafting: Bool = false) async throws -> PlannerReply {
        let request = try request(model: model, instructions: instructions, input: input, image: image, drafting: drafting)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            try Task.checkCancellation()
            throw DesktopError.unsupported("Ollama could not be reached. Start the local server and check the model in Settings.")
        }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw DesktopError.unsupported("Ollama did not complete the request. Check that the selected model is downloaded.")
        }
        return try decode(data, drafting: drafting)
    }

    static func request(model: String, instructions: String, input: String, image: String?,
                        drafting: Bool) throws -> URLRequest {
        let name = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 120, !name.lowercased().contains("cloud"),
              name.range(of: #"^[a-zA-Z0-9._:/-]+$"#, options: .regularExpression) != nil else {
            throw DesktopError.unsupported("Enter the name of a downloaded Ollama model.")
        }
        var task: [String: Any] = ["role": "user", "content": input]
        if let image, !drafting { task["images"] = [image] }
        let schema: [String: Any] = drafting ? [
            "type": "object", "required": ["draft"], "additionalProperties": false,
            "properties": ["draft": ["type": "string"]],
        ] : PlannerReply.schema(vision: image != nil)
        // The small Qwen VL model can exhaust the output budget before
        // emitting JSON. Prefill only the tested local model's response.
        // Never prefill a decision, control ID or any part of the draft.
        // Image prompts can echo the question with this prefix.
        let prefill = name.lowercased() == "qwen3-vl:2b" && (drafting || image == nil)
        var messages: [[String: Any]] = [["role": "system", "content": instructions], task]
        if prefill { messages.append(["role": "assistant", "content": "JSON:\n"]) }
        var prompt: [String: Any] = [
            "model": name,
            "messages": messages,
            "stream": false,
            "format": schema,
            "keep_alive": "5m",
            "options": ["temperature": drafting && !prefill ? 0.3 : 0.0, "num_predict": drafting ? 1536 : 1024, "num_ctx": 8192],
        ]
        if !drafting || prefill { prompt["think"] = false }
        var request = URLRequest(url: URL(string: "http://127.0.0.1:11434/api/chat")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: prompt)
        return request
    }

    static func decode(_ data: Data, drafting: Bool) throws -> PlannerReply {
        let incomplete = DesktopError.unsupported("Ollama returned an incomplete response. Try a shorter request.")
        guard let payload = try? JSONDecoder().decode(Response.self, from: data),
              payload.done, payload.doneReason == nil || payload.doneReason == "stop" else { throw incomplete }
        let content = Data(payload.message.content.utf8)
        if drafting {
            guard let draft = try? JSONDecoder().decode(Draft.self, from: content),
                  !draft.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  draft.draft.count <= 4000 else { throw incomplete }
            return PlannerReply(operation: "type", argument: draft.draft)
        }
        guard let reply = try? JSONDecoder().decode(PlannerReply.self, from: content) else { throw incomplete }
        return reply
    }

    private struct Draft: Decodable {
        let draft: String
    }

    private struct Response: Decodable {
        let done: Bool
        let doneReason: String?
        enum CodingKeys: String, CodingKey {
            case done, message
            case doneReason = "done_reason"
        }
        let message: Message

        struct Message: Decodable {
            let content: String
        }
    }
}
