import Foundation

/// A reference entry fetched from one of the Chinese Wikimedia sources for the
/// 解惑 (explain) mode. Kept deliberately small: a label, the resolved title,
/// a plain-text extract, and a permanent link back to the source page.
struct WikiSourceEntry: Equatable, Identifiable {
    enum Kind: String {
        case wikipedia
        case wiktionary
        case moedict

        var label: String {
            switch self {
            case .wikipedia: return "维基百科"
            case .wiktionary: return "维基词典"
            case .moedict: return "萌典"
            }
        }

        var host: String {
            switch self {
            case .wikipedia: return "zh.wikipedia.org"
            case .wiktionary: return "zh.wiktionary.org"
            case .moedict: return "www.moedict.tw"
            }
        }

        /// Render order in the panel: encyclopedia → dictionary → corpus.
        var order: Int {
            switch self {
            case .wikipedia: return 0
            case .wiktionary: return 1
            case .moedict: return 2
            }
        }
    }

    let kind: Kind
    let title: String
    let extract: String
    /// Permanent link to the exact revision we read (`oldid`), so the quote
    /// stays verifiable even if the article changes later.
    let pageURL: URL?

    var id: String { kind.rawValue }
}

// MARK: - Pure helpers (unit-testable without network)

enum WikiSourceQuery {
    /// Build the MediaWiki Action API URL for one term. `titles` is
    /// percent-encoded; `exintro` asks for just the lead section so a long
    /// article doesn't flood the panel; redirects are followed server-side.
    static func apiURL(kind: WikiSourceEntry.Kind, term: String) -> URL? {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if kind == .moedict {
            // 萌典 returns one JSON per term at /{term}.json (CORS + CC0 API).
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trimmed
            return URL(string: "https://\(kind.host)/a/\(encoded).json")
        }
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        let raw = "https://\(kind.host)/w/api.php?action=query&format=json&prop=extracts"
            + "&explaintext=1&exintro=1&redirects=1&titles=\(encoded)"
        return URL(string: raw)
    }

    /// Permanent article URL with the given revision id. Uses `oldid` so the
    /// excerpt can be traced back to exactly what was shown to the user.
    static func permanentURL(kind: WikiSourceEntry.Kind, pageID: Int) -> URL? {
        URL(string: "https://\(kind.host)/w/index.php?oldid=\(pageID)")
    }

    /// Fallback article URL by title when no revision id is available.
    static func articleURL(kind: WikiSourceEntry.Kind, title: String) -> URL? {
        let encoded = title.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? title
        switch kind {
        case .wikipedia, .wiktionary:
            return URL(string: "https://\(kind.host)/wiki/\(encoded)")
        case .moedict:
            return URL(string: "https://\(kind.host)/#/\(encoded)")
        }
    }

    /// Parse the `query.pages` object into a single entry. MediaWiki returns
    /// pages keyed by page id; the sentinel key "-1" means "not found".
    /// Returns nil when the term has no entry or carries no usable extract.
    static func parseEntry(kind: WikiSourceEntry.Kind, json: Data) -> WikiSourceEntry? {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else { return nil }
        switch kind {
        case .wikipedia, .wiktionary:
            return parseWikiEntry(kind: kind, object: object)
        case .moedict:
            return parseMoedictEntry(object: object)
        }
    }

    private static func parseWikiEntry(kind: WikiSourceEntry.Kind, object: [String: Any]) -> WikiSourceEntry? {
        guard
            let query = object["query"] as? [String: Any],
            let pages = query["pages"] as? [String: Any]
        else { return nil }

        for (key, value) in pages {
            guard key != "-1", let page = value as? [String: Any] else { continue }
            if page["missing"] != nil { continue }
            let title = page["title"] as? String ?? ""
            let rawExtract = page["extract"] as? String ?? ""
            let extract = cleanExtract(rawExtract)
            guard !extract.isEmpty else { continue }
            let pageID = page["pageid"] as? Int
            let url: URL?
            if let pageID {
                url = permanentURL(kind: kind, pageID: pageID)
            } else {
                url = articleURL(kind: kind, title: title)
            }
            return WikiSourceEntry(kind: kind, title: title, extract: extract, pageURL: url)
        }
        return nil
    }

    /// 萌典 JSON uses short keys: t=title, h=heteronyms, b=注音, p=拼音,
    /// d=definitions (f=释义, type=词性, q=书证引文, e=例句). Link markup
    /// wraps terms as `` `term~ `` and must be stripped for clean reading.
    private static func parseMoedictEntry(object: [String: Any]) -> WikiSourceEntry? {
        let title = cleanMoedictMarkup(object["t"] as? String ?? "")
        guard !title.isEmpty else { return nil }
        guard let heteronyms = object["h"] as? [[String: Any]], !heteronyms.isEmpty else { return nil }

        var lines: [String] = []
        for heteronym in heteronyms {
            let pinyin = heteronym["p"] as? String ?? ""
            let bopomofo = heteronym["b"] as? String ?? ""
            var pronunciation = cleanMoedictMarkup(pinyin)
            if !bopomofo.isEmpty {
                let cleanBopo = cleanMoedictMarkup(bopomofo)
                pronunciation = pronunciation.isEmpty ? cleanBopo : "\(pronunciation) · \(cleanBopo)"
            }
            if !pronunciation.isEmpty { lines.append("【读法】\(pronunciation)") }

            guard let definitions = heteronym["d"] as? [[String: Any]] else { continue }
            for definition in definitions {
                let type = cleanMoedictMarkup(definition["type"] as? String ?? "")
                let meaning = cleanMoedictMarkup(definition["f"] as? String ?? "")
                var line = type.isEmpty ? meaning : "[\(type)] \(meaning)"
                if let quotes = definition["q"] as? [String], let first = quotes.first {
                    let q = cleanMoedictMarkup(first)
                    if !q.isEmpty { line += "\n　书证：\(q)" }
                }
                if let examples = definition["e"] as? [String], let first = examples.first {
                    let ex = cleanMoedictMarkup(first)
                    if !ex.isEmpty { line += "\n　例：\(ex)" }
                }
                lines.append(line)
            }
        }
        let extract = cleanExtract(lines.joined(separator: "\n"))
        guard !extract.isEmpty else { return nil }
        return WikiSourceEntry(
            kind: .moedict,
            title: title,
            extract: extract,
            pageURL: articleURL(kind: .moedict, title: title)
        )
    }

    /// Strip 萌典's inline link markers: a term is wrapped as `` `term~ ``.
    static func cleanMoedictMarkup(_ raw: String) -> String {
        raw.replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "~", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Strip wiki-leftover markup and collapse blank lines so a lead section
    /// reads cleanly in the panel and through the speech synthesizer.
    static func cleanExtract(_ raw: String) -> String {
        var text = raw
        // MediaWiki plain-text extracts may keep pronunciation IPA in parens
        // and file/caption markers; drop the noisiest leftovers.
        text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n")
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    /// Cap the excerpt so one article can't dominate the whole panel.
    static func truncated(_ text: String, limit: Int = 600) -> String {
        guard text.count > limit else { return text }
        let end = text.index(text.startIndex, offsetBy: limit)
        return String(text[..<end]) + "…"
    }
}

// MARK: - Network service

/// Fetches Chinese Wikipedia / Wiktionary lead excerpts for the 解惑 mode.
/// Each source is independent: a failure in one never blocks the other.
enum WikiSourceService {
    /// Meaningful User-Agent — Wikimedia's 2026 rate-limit policy requires one.
    private static let userAgent = "AhaJieyu/0.2 (macOS translation app; local desktop use)"

    static func fetch(kind: WikiSourceEntry.Kind, term: String) async -> WikiSourceEntry? {
        guard let url = WikiSourceQuery.apiURL(kind: kind, term: term) else { return nil }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            guard var entry = WikiSourceQuery.parseEntry(kind: kind, json: data) else { return nil }
            entry = WikiSourceEntry(
                kind: entry.kind,
                title: entry.title,
                extract: WikiSourceQuery.truncated(entry.extract),
                pageURL: entry.pageURL
            )
            return entry
        } catch {
            return nil
        }
    }

    /// Fetch all three sources concurrently; returns whichever succeeded, in a
    /// stable order (百科 → 词典 → 萌典) so the layout doesn't jump around.
    static func fetchAll(term: String) async -> [WikiSourceEntry] {
        async let wiki = fetch(kind: .wikipedia, term: term)
        async let dict = fetch(kind: .wiktionary, term: term)
        async let moe = fetch(kind: .moedict, term: term)
        let entries = await [wiki, dict, moe].compactMap { $0 }
        return entries.sorted { $0.kind.order < $1.kind.order }
    }
}
