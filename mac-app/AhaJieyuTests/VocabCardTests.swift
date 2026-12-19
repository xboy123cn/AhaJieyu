import Foundation
import Testing
@testable import AhaJieyu

@Suite("VocabCardParser")
struct VocabCardParserTests {
    @Test("parses plain JSON")
    func parsesPlainJSON() {
        let text = #"{"word":"serendipity","meaning":"意外发现美好事物的运气","example":"Finding that café was pure serendipity.","exampleTranslation":"找到那家咖啡馆真是一场美丽的意外。"}"#
        let card = VocabCardParser.parse(text, target: "zh-Hans")
        #expect(card?.word == "serendipity")
        #expect(card?.meaning == "意外发现美好事物的运气")
        #expect(card?.example == "Finding that café was pure serendipity.")
        #expect(card?.exampleTranslation == "找到那家咖啡馆真是一场美丽的意外。")
        #expect(card?.target == "zh-Hans")
    }

    @Test("parses JSON wrapped in ```json fences")
    func parsesFencedJSON() {
        let text = "```json\n{\"word\":\"serendipity\",\"meaning\":\"意外发现美好事物的运气\",\"example\":\"e\",\"exampleTranslation\":\"et\"}\n```"
        #expect(VocabCardParser.parse(text, target: "zh-Hans")?.meaning == "意外发现美好事物的运气")
    }

    @Test("returns nil for garbage")
    func returnsNilForGarbage() {
        #expect(VocabCardParser.parse("无法解析", target: "zh-Hans") == nil)
    }

    @Test("missing fields become empty strings")
    func missingFieldsEmpty() {
        let card = VocabCardParser.parse("{\"word\":\"x\"}", target: "en")
        #expect(card?.word == "x")
        #expect(card?.meaning == "")
        #expect(card?.example == "")
    }
}

@Suite("CardExportStore CSV")
struct CardExportStoreTests {
    @Test("csvLine escapes comma, quote and newline")
    func csvEscapes() {
        let card = VocabCard(word: "a,b", meaning: "说\"你好\"", example: "line1\nline2",
                             exampleTranslation: "译", target: "zh-Hans", createdAt: Date())
        let line = CardExportStore.csvLine(for: card)
        #expect(line.contains("\"a,b\""))
        #expect(line.contains("\"说\"\"你好\"\""))
        #expect(line.contains("\"line1\nline2\""))
    }

    @Test("append creates header then one row per card")
    @MainActor
    func appendCreatesHeaderThenRows() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = CardExportStore(fileURL: url)
        try store.append(VocabCard(word: "alpha", meaning: "m", example: "e",
                                   exampleTranslation: "et", target: "zh-Hans", createdAt: Date()))
        try store.append(VocabCard(word: "beta", meaning: "m", example: "e",
                                   exampleTranslation: "et", target: "zh-Hans", createdAt: Date()))
        let text = try String(contentsOf: url, encoding: .utf8)
        let lines = text.split(separator: "\n").map(String.init)
        #expect(lines.first == CardExportStore.header)
        #expect(lines.count == 3)
        #expect(lines[1].contains("alpha"))
        #expect(lines[2].contains("beta"))
    }
}
