import Foundation

/// Turns a model reply into a `SentenceExample`. Tolerates ```json fences and
/// short prose around the object by reusing VocabCardParser's balanced-brace
/// extractor. Includes an ordered-string fallback for models that ignore the
/// JSON instruction and emit two plain lines instead.
enum SentenceParser {
    private struct Decoded: Decodable {
        let sentence: String?
        let translation: String?
        let explanation: String?
    }

    static func parse(_ text: String) -> SentenceExample? {
        if let object = VocabCardParser.extractJSONObject(text),
           let data = object.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(Decoded.self, from: data) {
            let sentence = cleaned(decoded.sentence)
            let translation = cleaned(decoded.translation)
            let explanation = cleaned(decoded.explanation)
            if !sentence.isEmpty {
                return SentenceExample(sentence: sentence,
                                       translation: translation,
                                       explanation: explanation)
            }
        }
        return parsePlainLines(text)
    }

    /// Fallback: first non-empty line is the sentence, the second (if it looks
    /// like Chinese) is the translation, and the rest is the explanation. Keeps
    /// the old two-line behaviour when no translation is present.
    private static func parsePlainLines(_ text: String) -> SentenceExample? {
        let lines = text.split(separator: "\n").map { cleaned(String($0)) }.filter { !$0.isEmpty }
        guard let first = lines.first else { return nil }
        var translation = ""
        var explanationLines = Array(lines.dropFirst())
        // Only treat line 2 as the translation when there is a line 3 (i.e. the
        // model emitted sentence / translation / explanation). With just two
        // lines keep the legacy behaviour: line 2 is the explanation.
        if explanationLines.count >= 2, let second = explanationLines.first, containsChinese(second) {
            translation = second
            explanationLines = Array(explanationLines.dropFirst())
        }
        return SentenceExample(
            sentence: first,
            translation: translation,
            explanation: explanationLines.joined(separator: "\n")
        )
    }

    /// True when the string has at least one CJK ideograph — enough to tell a
    /// Chinese translation line apart from the foreign-language sentence.
    private static func containsChinese(_ s: String) -> Bool {
        for scalar in s.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) { return true }
        }
        return false
    }

    private static func cleaned(_ raw: String?) -> String {
        var s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip a single pair of wrapping quotes some models add inside JSON.
        if s.count >= 2, s.hasPrefix("\""), s.hasSuffix("\"") {
            s = String(s.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }
}
