import Foundation

/// A provider can receive only the observation approved for this step.
/// Keep credentials out of defaults, redirects, diagnostics and the prompt.
enum RemotePlanner {
    static func request(provider: PlannerBackend, model: String, key: String, instructions: String,
                        input: String, image: String?) throws -> URLRequest {
        guard provider.isRemote, !key.isEmpty, !key.contains(where: { $0.isWhitespace }),
              !model.isEmpty, model.count <= 120 else {
            throw DesktopError.unsupported("Set a model and API key for this provider in Settings.")
        }
        let openAI = provider == .openAI
        let endpoint = openAI ? "https://api.openai.com/v1/responses" : "https://api.anthropic.com/v1/messages"
        var request = URLRequest(url: URL(string: endpoint)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let schema = PlannerReply.schema(vision: image != nil)
        let body: [String: Any]
        if openAI {
            request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            var content: [[String: Any]] = [["type": "input_text", "text": input]]
            if let image { content.append(["type": "input_image", "image_url": "data:image/jpeg;base64," + image]) }
            let format: [String: Any] = ["type": "json_schema", "name": "desktop_step",
                                         "strict": true, "schema": schema]
            body = ["model": model, "store": false, "instructions": instructions,
                    "input": [["role": "user", "content": content]], "text": ["format": format],
                    "max_output_tokens": 1024]
        } else {
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            var content: [[String: Any]] = [["type": "text", "text": input]]
            if let image {
                let source = ["type": "base64", "media_type": "image/jpeg", "data": image]
                content.append(["type": "image", "source": source])
            }
            let format: [String: Any] = ["type": "json_schema", "schema": schema]
            body = ["model": model, "system": instructions, "max_tokens": 1024,
                    "messages": [["role": "user", "content": content]], "output_config": ["format": format]]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    static func decode(_ data: Data, provider: PlannerBackend) throws -> PlannerReply {
        let failure = DesktopError.unsupported("The provider did not return a complete action. No input was sent.")
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw failure }
        let value: String?
        if provider == .openAI {
            guard root["status"] as? String == "completed",
                  let outputs = root["output"] as? [[String: Any]] else { throw failure }
            let message = outputs.first { $0["type"] as? String == "message" }
            let blocks = message?["content"] as? [[String: Any]]
            value = blocks?.first { $0["type"] as? String == "output_text" }?["text"] as? String
        } else {
            guard provider == .anthropic, root["stop_reason"] as? String == "end_turn",
                  let blocks = root["content"] as? [[String: Any]] else { throw failure }
            value = blocks.first { $0["type"] as? String == "text" }?["text"] as? String
        }
        guard let value, let result = try? JSONDecoder().decode(PlannerReply.self, from: Data(value.utf8)) else {
            throw failure
        }
        return result
    }

    static func propose(provider: PlannerBackend, model: String, key: String, instructions: String,
                        input: String, image: String?) async throws -> PlannerReply {
        let request = try request(provider: provider, model: model, key: key, instructions: instructions,
                                  input: input, image: image)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 60
        config.urlCache = nil
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw DesktopError.unsupported("Provider returned HTTP \(code). Check the model, key and quota.")
        }
        return try decode(data, provider: provider)
    }
}
