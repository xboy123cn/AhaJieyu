import Foundation

/// Errors specific to decoding the MiniMax TTS audio payload.
enum MiniMaxTTSError: LocalizedError {
    case emptyAudio
    case invalidHex

    var errorDescription: String? {
        switch self {
        case .emptyAudio:
            return String(localized: "The voice service returned no audio.")
        case .invalidHex:
            return String(localized: "The voice service returned malformed audio.")
        }
    }
}

/// Request body for MiniMax's native T2A v2 endpoint. Pure function for tests.
func miniMaxTTSRequestBody(model: String, text: String, voiceId: String) -> [String: Any] {
    [
        "model": model,
        "text": text,
        "voice_setting": ["voice_id": voiceId],
        "audio_setting": ["format": "mp3"],
        "stream": false
    ]
}

/// Decode MiniMax's hex-encoded audio string into raw mp3 bytes.
/// Odd length or any non-hex character throws; empty throws `.emptyAudio`.
func decodeHexAudio(_ hex: String) throws -> Data {
    guard !hex.isEmpty else { throw MiniMaxTTSError.emptyAudio }
    let chars = Array(hex)
    guard chars.count % 2 == 0 else { throw MiniMaxTTSError.invalidHex }

    func nibble(_ c: Character) -> UInt8? {
        switch c {
        case "0"..."9": return UInt8(c.unicodeScalars.first!.value - 48)
        case "a"..."f": return UInt8(c.unicodeScalars.first!.value - 87)
        case "A"..."F": return UInt8(c.unicodeScalars.first!.value - 55)
        default: return nil
        }
    }

    var data = Data()
    data.reserveCapacity(chars.count / 2)
    var i = 0
    while i < chars.count {
        guard let high = nibble(chars[i]), let low = nibble(chars[i + 1]) else {
            throw MiniMaxTTSError.invalidHex
        }
        data.append((high << 4) | low)
        i += 2
    }
    return data
}

/// Synthesizes speech via MiniMax's native `/v1/t2a_v2` endpoint using the
/// caller's key/base URL (reuses the app's configured provider credentials).
struct MiniMaxTTSService {
    /// Default model: turbo is cheaper than hd and good enough for single words.
    static let defaultModel = "speech-02-turbo"

    func synthesize(
        _ text: String,
        voiceId: String,
        apiKey: String,
        baseURL: String,
        model: String = MiniMaxTTSService.defaultModel
    ) async throws -> Data {
        guard !apiKey.isEmpty else { throw TranslationError.missingAPIKey }
        guard let url = URL(string: trimmedBaseURL(baseURL) + "/v1/t2a_v2") else {
            throw TranslationError.invalidBaseURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: miniMaxTTSRequestBody(model: model, text: text, voiceId: voiceId)
        )

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw TranslationError.invalidResponse }
        guard (200 ..< 300).contains(http.statusCode) else {
            throw TranslationError.http(status: http.statusCode, body: await collectBody(bytes))
        }

        let body = await collectBody(bytes)
        guard let json = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any],
              let data = json["data"] as? [String: Any],
              let hex = data["audio"] as? String
        else { throw TranslationError.invalidResponse }
        return try decodeHexAudio(hex)
    }
}
