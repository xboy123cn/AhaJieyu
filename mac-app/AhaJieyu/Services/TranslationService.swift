import Foundation

/// One turn of prior conversation. Providers that support a message array
/// (OpenAI-compatible, Anthropic) serialize these verbatim; the on-device model
/// folds them into a single prompt via `appleFoundationPrompt(for:)`.
struct ChatMessage: Equatable {
    enum Role: String { case user, assistant }

    var role: Role
    var content: String

    static func user(_ content: String) -> ChatMessage {
        .init(role: .user, content: content)
    }

    static func assistant(_ content: String) -> ChatMessage {
        .init(role: .assistant, content: content)
    }
}

/// A normalized chat request, independent of provider wire format.
struct ChatRequest {
    var baseURL: String
    var apiKey: String
    var model: String
    var system: String
    var user: String
    var thinking: ThinkingMode = .off
    /// Which vendor is serving this request. Only used to respect vendor-specific
    /// wire quirks (e.g. Claude's compatibility layer rejects low temperature).
    /// Defaults to the generic compatible provider so existing callers/tests
    /// keep compiling unchanged.
    var provider: Provider = .compatible
    /// Earlier turns of the conversation, oldest first. Empty means a single
    /// translation with no follow-up context (the default, so old callers don't
    /// need to change).
    var history: [ChatMessage] = []
    /// Resolved target language name (e.g. "English"). Only used by translation-
    /// only models like qwen-mt, which take it via `translation_options` rather
    /// than a system prompt. Optional so existing callers keep compiling.
    var targetLanguage: String? = nil
}

/// Prompt text for the on-device Foundation Model, which has no message-array
/// API. With no history this is just the current user text (existing behavior);
/// with history it folds prior turns into a labeled block so the model keeps
/// context within a single `streamResponse` call.
func appleFoundationPrompt(for request: ChatRequest) -> String {
    guard !request.history.isEmpty else { return request.user }
    let prior = request.history.map { message in
        let label = message.role == .user ? "用户" : "助手"
        return "\(label): \(message.content)"
    }.joined(separator: "\n")
    return """
    以下是之前的问答，请参考它回答最后的问题：
    \(prior)

    用户: \(request.user)
    """
}

enum TranslationError: LocalizedError {
    case missingAPIKey
    case invalidBaseURL
    case http(status: Int, body: String)
    case invalidResponse
    case network(String)
    case localModelUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return String(localized: "No API key set. Add one in Settings.")
        case .invalidBaseURL:
            return String(localized: "Invalid Base URL. Check Settings.")
        case .localModelUnavailable(let message):
            return message
        case .http(let status, let body):
            let detail = Self.friendlyBody(body)
            return "\(String(localized: "Request failed")) (HTTP \(status)): \(detail)"
        case .invalidResponse:
            return String(localized: "Couldn't parse the model response.")
        case .network(let message):
            return "\(String(localized: "Network error")): \(message)"
        }
    }

    /// Pulls a human message out of an OpenAI/Anthropic-style error body.
    private static func friendlyBody(_ body: String) -> String {
        guard let data = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] as? [String: Any] else {
            return body.isEmpty ? String(localized: "(no response body)") : body
        }
        return (error["message"] as? String) ?? (error["type"] as? String) ?? body
    }
}

protocol TranslationService {
    /// Streams incremental text deltas until the response completes.
    func stream(_ request: ChatRequest) -> AsyncThrowingStream<String, Error>
}

enum ServiceFactory {
    static func make(for provider: Provider) -> TranslationService {
        switch provider {
        case .appleFoundation: return AppleFoundationModelService()
        // Every cloud provider — including Claude via Anthropic's official
        // OpenAI-compatibility layer — speaks /v1/chat/completions. One path
        // means one streaming parser and one place to fix vendor quirks.
        default: return OpenAICompatibleService()
        }
    }
}

/// Trims trailing slashes from a base URL.
func trimmedBaseURL(_ raw: String) -> String {
    var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    while s.hasSuffix("/") { s.removeLast() }
    return s
}

/// Normalizes thrown errors to `TranslationError`.
func asTranslationError(_ error: Error) -> Error {
    if error is TranslationError { return error }
    if let urlError = error as? URLError { return TranslationError.network(urlError.localizedDescription) }
    return TranslationError.network(error.localizedDescription)
}

/// Drains an SSE byte stream's remaining lines into a single string (for error bodies).
func collectBody(_ bytes: URLSession.AsyncBytes) async -> String {
    var body = ""
    if let lines = try? await collectLines(bytes) { body = lines }
    return body
}

private func collectLines(_ bytes: URLSession.AsyncBytes) async throws -> String {
    var body = ""
    for try await line in bytes.lines { body += line + "\n" }
    return body
}
