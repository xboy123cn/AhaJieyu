import Foundation

/// Alibaba Cloud Bailian CosyVoice TTS via the native SpeechSynthesizer
/// endpoint. Returns an audio URL which we download into raw bytes.
enum DashScopeTTSError: LocalizedError {
    case noAudioURL

    var errorDescription: String? {
        switch self {
        case .noAudioURL:
            return String(localized: "语音服务没有返回音频地址。")
        }
    }
}

/// Native endpoint body for CosyVoice. Pure function for tests.
func dashScopeTTSRequestBody(model: String, text: String, voice: String) -> [String: Any] {
    [
        "model": model,
        "input": [
            "text": text,
            "voice": voice,
            "format": "mp3",
            "sample_rate": 24000,
        ],
    ]
}

/// Derives the native API base from the configured OpenAI-compatible base.
/// e.g. `https://dashscope.aliyuncs.com/compatible-mode` -> `https://dashscope.aliyuncs.com`
func dashScopeNativeBase(_ configuredBase: String) -> String {
    var s = trimmedBaseURL(configuredBase)
    for suffix in ["/compatible-mode/v1", "/compatible-mode", "/v1"] {
        if s.hasSuffix(suffix) {
            s = String(s.dropLast(suffix.count))
            break
        }
    }
    return s
}

/// Extracts `output.audio.url` from a SpeechSynthesizer JSON response.
func dashScopeAudioURL(_ data: Data) -> String? {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let output = json["output"] as? [String: Any],
          let audio = output["audio"] as? [String: Any]
    else { return nil }
    if let url = audio["url"] as? String, !url.isEmpty { return url }
    // SSE/non-streaming may return base64 `data` instead of a URL.
    if let b64 = audio["data"] as? String, !b64.isEmpty {
        return "data:audio/mp3;base64,\(b64)"
    }
    return nil
}

struct DashScopeTTSService {
    /// cosyvoice-v3-flash is fast and supports the built-in long* voices.
    static let defaultModel = "cosyvoice-v3-flash"

    func synthesize(
        _ text: String,
        voice: String,
        apiKey: String,
        baseURL: String,
        model: String = DashScopeTTSService.defaultModel
    ) async throws -> Data {
        guard !apiKey.isEmpty else { throw TranslationError.missingAPIKey }
        let native = dashScopeNativeBase(baseURL)
        guard let url = URL(string: native + "/api/v1/services/audio/tts/SpeechSynthesizer") else {
            throw TranslationError.invalidBaseURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: dashScopeTTSRequestBody(model: model, text: text, voice: voice)
        )

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw TranslationError.invalidResponse }
        guard (200 ..< 300).contains(http.statusCode) else {
            throw TranslationError.http(status: http.statusCode, body: await collectBody(bytes))
        }
        let body = await collectBody(bytes)
        guard let audioURL = dashScopeAudioURL(Data(body.utf8)) else { throw DashScopeTTSError.noAudioURL }

        // data: URL (base64 payload) needs no second network hop.
        if audioURL.hasPrefix("data:"),
           let comma = audioURL.firstIndex(of: ","),
           let raw = Data(base64Encoded: String(audioURL[audioURL.index(after: comma)...])) {
            return raw
        }
        guard let mediaURL = URL(string: audioURL) else { throw TranslationError.invalidResponse }
        let (audio, mediaResponse) = try await URLSession.shared.data(from: mediaURL)
        guard let mediaHTTP = mediaResponse as? HTTPURLResponse,
              (200 ..< 300).contains(mediaHTTP.statusCode) else {
            throw TranslationError.invalidResponse
        }
        return audio
    }
}
