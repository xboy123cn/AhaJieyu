import Foundation

/// Streams from any OpenAI-style `/v1/chat/completions` endpoint
/// (OpenAI, DeepSeek, Moonshot, OpenRouter, Ollama, ...).
struct OpenAICompatibleService: TranslationService {
    func stream(_ request: ChatRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard !request.apiKey.isEmpty else { throw TranslationError.missingAPIKey }
                    guard let url = URL(string: trimmedBaseURL(request.baseURL) + "/v1/chat/completions") else {
                        throw TranslationError.invalidBaseURL
                    }

                    var urlRequest = URLRequest(url: url)
                    urlRequest.httpMethod = "POST"
                    urlRequest.setValue("Bearer \(request.apiKey)", forHTTPHeaderField: "Authorization")
                    urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    urlRequest.httpBody = try JSONSerialization.data(
                        withJSONObject: openAICompatibleRequestBody(request)
                    )

                    let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
                    guard let http = response as? HTTPURLResponse else { throw TranslationError.invalidResponse }
                    guard (200 ..< 300).contains(http.statusCode) else {
                        throw TranslationError.http(status: http.statusCode, body: await collectBody(bytes))
                    }

                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        if let data = payload.data(using: .utf8),
                           let chunk = try? JSONDecoder().decode(StreamChunk.self, from: data),
                           let delta = chunk.choices.first?.delta.content, !delta.isEmpty
                        {
                            continuation.yield(delta)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: asTranslationError(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// JSON body for `/v1/chat/completions`. Off disables thinking; On omits the
/// fields so the host keeps its default (Ollama: on for Qwen 3/3.5).
func openAICompatibleRequestBody(_ request: ChatRequest) -> [String: Any] {
    // Qwen-MT is a translation-only model: exactly one `user` message whose
    // content is the raw text, language via `translation_options`. It rejects
    // `system` roles ("Role must be in [user, assistant]") and multi-turn
    // history. Detect by model name — a Qwen provider can run either kind.
    if Provider.isTranslationOnlyModel(request.model) {
        var mtBody: [String: Any] = [
            "model": request.model,
            "messages": [["role": "user", "content": request.user]],
            "stream": true
        ]
        let target = mtTargetLanguage(request.targetLanguage ?? request.system)
        mtBody["translation_options"] = [
            "source_lang": "auto",
            "target_lang": target
        ]
        return mtBody
    }

    var messages: [[String: String]] = [["role": "system", "content": request.system]]
    messages += request.history.map { ["role": $0.role.rawValue, "content": $0.content] }
    messages.append(["role": "user", "content": request.user])

    var body: [String: Any] = [
        "model": request.model,
        "messages": messages,
        "stream": true
    ]
    // Claude 4.7+ (via Anthropic's OpenAI-compatible layer) returns 400 for
    // temperature < 1 or a non-default top_p. Omit sampling knobs entirely.
    if !request.provider.omitsSamplingKnobs {
        body["temperature"] = 0.2
    }
    if request.thinking == .off {
        body["reasoning_effort"] = "none"
        body["think"] = false
    }
    return body
}

/// Map the app's canonical prompt language name to the exact English name
/// Qwen-MT expects in `translation_options.target_lang`. Input may be a stored
/// language name or the full system prompt (fallback when no explicit field).
/// Unknown/custom languages pass through unchanged.
func mtTargetLanguage(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    // If a full system prompt was passed, pull "into <Language>." out of it.
    var name = trimmed
    if trimmed.contains("Translate the user's text into ") {
        if let tail = trimmed.components(separatedBy: "Translate the user's text into ").last,
           let untilDot = tail.components(separatedBy: ".").first {
            name = untilDot.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
    switch name {
    case "Simplified Chinese": return "Chinese"
    case "Traditional Chinese": return "Traditional Chinese"
    case "Filipino": return "Tagalog"
    case "Persian": return "Western Persian"
    default: return name
    }
}

private struct StreamChunk: Decodable {
    struct Choice: Decodable {
        struct Delta: Decodable { let content: String? }
        let delta: Delta
    }

    let choices: [Choice]
}
