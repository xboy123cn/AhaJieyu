import Foundation

/// A model id returned by a provider's `GET /v1/models`, with a coarse hint
/// for whether it is a cheap/fast pick for one-line translation. Providers
/// return wildly different catalogs, so the hint is heuristic and purely
/// advisory — it never blocks a user from choosing any id they want.
struct AvailableModel: Identifiable, Hashable {
    var id: String { name }
    let name: String
    /// Cheap/fast models suitable for translation; flagship reasoning models
    /// are slow and costly for the app's one-sentence workload.
    let isLightweight: Bool
    /// Lower sorts first: fastest picks, then other light models, then heavy.
    let priority: Int
    /// Short reason shown next to heavy models in the picker.
    let note: String?

    init(name: String) {
        self.name = name
        let lower = name.lowercased()
        let heavyTokens = ["opus", "fable", "reasoner", "reasoning", "o1", "o3", "o4",
                           "deepseek-r1", "-r1", "pro", "max", "ultra", "thinking", "speciale"]
        let fastestTokens = ["flash", "mini", "haiku", "turbo", "qwen-mt"]
        let lightTokens = ["chat", "qwen-plus", "gpt-4o", "3-5-sonnet", "m2"]
        let isHeavy = heavyTokens.contains { lower.contains($0) }
        let isFastest = fastestTokens.contains { lower.contains($0) }
        let isLight = isFastest || lightTokens.contains { lower.contains($0) }
        self.isLightweight = isLight && !isHeavy
        self.priority = isHeavy ? 3 : (isFastest ? 0 : (isLight && !isHeavy ? 1 : 2))
        self.note = isHeavy ? "旗舰/推理模型：翻译偏慢偏贵，建议只在需要深度推理时选" : nil
    }
}

/// Fetches the live model list from an OpenAI-compatible `/v1/models` endpoint.
/// Same wire format across DeepSeek, MiniMax, Qwen, OpenAI, Claude's
/// compatibility layer, Ollama and most gateways — one implementation fits all.
enum ModelListService {
    /// Fetch and parse model ids. Throws a friendly `TranslationError` on
    /// network/HTTP failures so Settings can show it verbatim.
    static func fetch(apiKey: String, baseURL: String, isAnthropic: Bool = false) async throws -> [AvailableModel] {
        let base = trimmedBaseURL(baseURL)
        guard !base.isEmpty, let url = URL(string: base + "/v1/models") else {
            throw TranslationError.invalidBaseURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        if isAnthropic {
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TranslationError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw TranslationError.http(status: http.statusCode, body: String(data: data, encoding: .utf8) ?? "")
        }
        return parse(data)
    }

    /// Pure parser: accepts the standard `{"data":[{"id":"..."}]}` shape and
    /// tolerates a few vendor variants (`name` instead of `id`, bare strings).
    static func parse(_ data: Data) -> [AvailableModel] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let raw = json["data"] as? [Any] ?? json["models"] as? [Any] ?? []
        var names: [String] = []
        for item in raw {
            if let str = item as? String {
                names.append(str)
            } else if let obj = item as? [String: Any] {
                let name = (obj["id"] as? String) ?? (obj["name"] as? String) ?? ""
                if !name.isEmpty { names.append(name) }
            }
        }
        // De-dup, then sort fastest picks first, light models next, heavy last.
        let unique = Array(Set(names)).sorted()
        return unique.map { AvailableModel(name: $0) }
            .sorted { $0.priority == $1.priority ? $0.name < $1.name : $0.priority < $1.priority }
    }
}
