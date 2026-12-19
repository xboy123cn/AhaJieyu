import Foundation

/// Turns a model reply into a `VocabCard`. Tolerates ```json fences and short
/// prose before/after the object by extracting the first balanced `{...}` block.
enum VocabCardParser {
    private struct Decoded: Decodable {
        let word: String?
        let meaning: String?
        let example: String?
        let exampleTranslation: String?
    }

    static func parse(_ text: String, target: String) -> VocabCard? {
        guard let object = extractJSONObject(text),
              let data = object.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Decoded.self, from: data)
        else { return nil }

        return VocabCard(
            word: decoded.word ?? "",
            meaning: decoded.meaning ?? "",
            example: decoded.example ?? "",
            exampleTranslation: decoded.exampleTranslation ?? "",
            target: target,
            createdAt: Date()
        )
    }

    /// Finds the first balanced `{...}` in `text`, ignoring quotes so braces
    /// inside string values don't end the object early. Internal so the
    /// sentence parser can share the same tolerant extraction.
    static func extractJSONObject(_ text: String) -> String? {
        let chars = Array(text)
        var start: Int?
        var depth = 0
        var inString = false
        var escaped = false

        for (i, ch) in chars.enumerated() {
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
                continue
            }
            switch ch {
            case "{":
                if start == nil { start = i }
                depth += 1
            case "}":
                guard start != nil else { continue }
                depth -= 1
                if depth == 0, let s = start {
                    return String(chars[s...i])
                }
            case "\"":
                inString = true
            default:
                break
            }
        }
        return nil
    }
}
