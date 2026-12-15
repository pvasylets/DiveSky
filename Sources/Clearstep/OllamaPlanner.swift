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

    static func propose(model: String, instructions: String, input: String, image: String?) async throws -> PlannerReply {
        let name = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 120, !name.lowercased().contains("cloud"),
              name.range(of: #"^[a-zA-Z0-9._:/-]+$"#, options: .regularExpression) != nil else {
            throw DesktopError.unsupported("Enter the name of a downloaded Ollama model.")
        }
        var task: [String: Any] = ["role": "user", "content": input]
        if let image { task["images"] = [image] }
        let schema = PlannerReply.schema(vision: image != nil)
        let prompt: [String: Any] = [
            "model": name,
            "messages": [
                ["role": "system", "content": instructions],
                task,
            ],
            "stream": false,
            "think": false,
            "format": schema,
            "keep_alive": "5m",
            "options": ["temperature": 0, "num_predict": 1024, "num_ctx": 8192],
        ]
        var request = URLRequest(url: URL(string: "http://127.0.0.1:11434/api/chat")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: prompt)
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
        guard let payload = try? JSONDecoder().decode(Response.self, from: data),
              payload.done,
              let reply = try? JSONDecoder().decode(PlannerReply.self, from: Data(payload.message.content.utf8)) else {
            throw DesktopError.unsupported("Ollama returned an incomplete action. Try a more specific command.")
        }
        return reply
    }

    private struct Response: Decodable {
        let done: Bool
        let message: Message

        struct Message: Decodable {
            let content: String
        }
    }
}
