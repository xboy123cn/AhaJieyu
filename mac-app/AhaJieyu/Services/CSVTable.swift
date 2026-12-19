import Foundation

/// Minimal RFC 4180 reader/writer shared by the vocab-card and clipboard CSV
/// files. Handles quoted fields containing commas, newlines and doubled quotes,
/// a UTF-8 BOM, and mixed CRLF/LF line endings. Pure value logic — no file I/O,
/// so it can be unit-tested without touching disk.
enum CSVTable {
    /// Parses CSV text into rows of fields. A trailing blank line is ignored;
    /// blank lines inside the file are kept as `[""]` so row indices stay stable.
    static func parse(_ text: String) -> [[String]] {
        let cleaned = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        let chars = Array(cleaned)
        var rows: [[String]] = []
        var field = ""
        var row: [String] = []
        var inQuotes = false
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(ch)
                }
            } else {
                switch ch {
                case "\"":
                    inQuotes = true
                case ",":
                    row.append(field)
                    field = ""
                case "\n":
                    row.append(field)
                    rows.append(row)
                    row = []
                    field = ""
                case "\r":
                    // Skip CR; a following LF will close the row. CRLF is the
                    // common export format, lone CR is treated as a line break.
                    if i + 1 >= chars.count || chars[i + 1] != "\n" {
                        row.append(field)
                        rows.append(row)
                        row = []
                        field = ""
                    }
                default:
                    field.append(ch)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        // A single trailing newline produces an extra empty row; drop only that.
        if rows.last == [""] { rows.removeLast() }
        return rows
    }

    /// Quotes every field (doubling internal quotes). Multiline fields stay
    /// inside the quotes, so `{ }` parsing needs no special newline handling.
    static func line(_ fields: [String]) -> String {
        fields.map { quote($0) }.joined(separator: ",")
    }

    static func quote(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
}
