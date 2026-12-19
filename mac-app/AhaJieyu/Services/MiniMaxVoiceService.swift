import Foundation

/// One entry from MiniMax `/v1/get_voice` (system_voice array).
struct MiniMaxVoice: Equatable {
    var voiceID: String
    var voiceName: String
    var description: String
    /// "zh" or "en", inferred from the voice id/name for language pairing.
    var language: String
}

/// Parses the `/v1/get_voice` JSON into selectable voices. Pure function so it
/// can be unit-tested without a network call. Copes with `description` being
/// either a string or an array of strings (the API has used both).
enum MiniMaxVoiceParser {
    static func parse(_ data: Data) -> [MiniMaxVoice] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let system = json["system_voice"] as? [[String: Any]]
        else { return [] }

        return system.compactMap { entry in
            guard let id = (entry["voice_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !id.isEmpty
            else { return nil }
            let name = (entry["voice_name"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let desc = descriptionText(entry["description"])
            return MiniMaxVoice(
                voiceID: id,
                voiceName: name?.isEmpty == false ? name! : id,
                description: desc,
                language: inferLanguage(id: id, name: name ?? "", description: desc)
            )
        }
    }

    private static func descriptionText(_ raw: Any?) -> String {
        if let one = raw as? String { return one }
        if let many = raw as? [String] { return many.joined(separator: " ") }
        return ""
    }

    /// Chinese/English inference is heuristic but only steers the auto-switch
    /// between a Chinese and English voice for a given text language — a wrong
    /// guess still reads correctly, it just keeps the configured voice.
    static func inferLanguage(id: String, name: String, description: String) -> String {
        let haystack = "\(id) \(name) \(description)".lowercased()
        let englishMarkers = ["english", "en_us", "en-gb", "american", "british"]
        if englishMarkers.contains(where: { haystack.contains($0) }) { return "en" }
        return "zh"
    }
}

/// Fetches the available voices from MiniMax's native `/v1/get_voice`.
struct MiniMaxVoiceService {
    func fetch(apiKey: String, baseURL: String) async throws -> [MiniMaxVoice] {
        guard !apiKey.isEmpty else { throw TranslationError.missingAPIKey }
        guard let url = URL(string: trimmedBaseURL(baseURL) + "/v1/get_voice") else {
            throw TranslationError.invalidBaseURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["voice_type": "all"])

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw TranslationError.invalidResponse }
        guard (200 ..< 300).contains(http.statusCode) else {
            throw TranslationError.http(status: http.statusCode, body: await collectBody(bytes))
        }
        return MiniMaxVoiceParser.parse(Data(await collectBody(bytes).utf8))
    }
}
