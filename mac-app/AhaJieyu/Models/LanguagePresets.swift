import Foundation
import NaturalLanguage

/// LLM-facing language names and the picker resolution that maps a stored
/// string onto (preset selection, custom text). Pure, so the derivation is
/// unit-testable without SwiftUI.
///
/// The stored / prompt language name is ALWAYS the English name below — it is
/// interpolated into the system prompt ("Translate the user's text into …").
/// Only the UI label is localized (flag + Chinese name) via `displayLabel`.
enum LanguagePresets {
    /// Canonical prompt names paired with `NLLanguage` for language detection.
    static let named: [(name: String, language: NLLanguage)] = [
        ("English", .english),
        ("Simplified Chinese", .simplifiedChinese),
        ("Traditional Chinese", .traditionalChinese),
        ("Japanese", .japanese),
        ("Korean", .korean),
        ("French", .french),
        ("German", .german),
        ("Spanish", .spanish),
        ("Portuguese", .portuguese),
        ("Italian", .italian),
        ("Russian", .russian),
        ("Arabic", .arabic),
        ("Dutch", NLLanguage(rawValue: "nl")),
        ("Swedish", NLLanguage(rawValue: "sv")),
        ("Norwegian", NLLanguage(rawValue: "no")),
        ("Danish", NLLanguage(rawValue: "da")),
        ("Finnish", NLLanguage(rawValue: "fi")),
        ("Polish", NLLanguage(rawValue: "pl")),
        ("Turkish", NLLanguage(rawValue: "tr")),
        ("Greek", NLLanguage(rawValue: "el")),
        ("Hebrew", NLLanguage(rawValue: "he")),
        ("Hindi", NLLanguage(rawValue: "hi")),
        ("Thai", NLLanguage(rawValue: "th")),
        ("Vietnamese", NLLanguage(rawValue: "vi")),
        ("Indonesian", NLLanguage(rawValue: "id")),
        ("Malay", NLLanguage(rawValue: "ms")),
        ("Ukrainian", NLLanguage(rawValue: "uk")),
        ("Czech", NLLanguage(rawValue: "cs")),
        ("Hungarian", NLLanguage(rawValue: "hu")),
        ("Romanian", NLLanguage(rawValue: "ro")),
        ("Bulgarian", NLLanguage(rawValue: "bg")),
        ("Croatian", NLLanguage(rawValue: "hr")),
        ("Serbian", NLLanguage(rawValue: "sr")),
        ("Slovak", NLLanguage(rawValue: "sk")),
        ("Slovenian", NLLanguage(rawValue: "sl")),
        ("Lithuanian", NLLanguage(rawValue: "lt")),
        ("Latvian", NLLanguage(rawValue: "lv")),
        ("Estonian", NLLanguage(rawValue: "et")),
        ("Belarusian", NLLanguage(rawValue: "be")),
        ("Persian", NLLanguage(rawValue: "fa")),
        ("Urdu", NLLanguage(rawValue: "ur")),
        ("Bengali", NLLanguage(rawValue: "bn")),
        ("Tamil", NLLanguage(rawValue: "ta")),
        ("Telugu", NLLanguage(rawValue: "te")),
        ("Swahili", NLLanguage(rawValue: "sw")),
        ("Filipino", NLLanguage(rawValue: "tl")),
        ("Afrikaans", NLLanguage(rawValue: "af")),
        ("Catalan", NLLanguage(rawValue: "ca")),
        ("Irish", NLLanguage(rawValue: "ga")),
        ("Icelandic", NLLanguage(rawValue: "is")),
    ]

    /// Flag + Chinese name shown in pickers. Traditional Chinese deliberately
    /// uses the Hong Kong flag (🇭🇰); Simplified uses 🇨🇳. Keyed by the canonical
    /// English prompt name; custom languages fall back to their raw text.
    static let displayLabels: [String: String] = [
        "English": "🇺🇸 英语",
        "Simplified Chinese": "🇨🇳 简体中文",
        "Traditional Chinese": "🇭🇰 繁体中文",
        "Japanese": "🇯🇵 日语",
        "Korean": "🇰🇷 韩语",
        "French": "🇫🇷 法语",
        "German": "🇩🇪 德语",
        "Spanish": "🇪🇸 西班牙语",
        "Portuguese": "🇵🇹 葡萄牙语",
        "Italian": "🇮🇹 意大利语",
        "Russian": "🇷🇺 俄语",
        "Arabic": "🇸🇦 阿拉伯语",
        "Dutch": "🇳🇱 荷兰语",
        "Swedish": "🇸🇪 瑞典语",
        "Norwegian": "🇳🇴 挪威语",
        "Danish": "🇩🇰 丹麦语",
        "Finnish": "🇫🇮 芬兰语",
        "Polish": "🇵🇱 波兰语",
        "Turkish": "🇹🇷 土耳其语",
        "Greek": "🇬🇷 希腊语",
        "Hebrew": "🇮🇱 希伯来语",
        "Hindi": "🇮🇳 印地语",
        "Thai": "🇹🇭 泰语",
        "Vietnamese": "🇻🇳 越南语",
        "Indonesian": "🇮🇩 印尼语",
        "Malay": "🇲🇾 马来语",
        "Ukrainian": "🇺🇦 乌克兰语",
        "Czech": "🇨🇿 捷克语",
        "Hungarian": "🇭🇺 匈牙利语",
        "Romanian": "🇷🇴 罗马尼亚语",
        "Bulgarian": "🇧🇬 保加利亚语",
        "Croatian": "🇭🇷 克罗地亚语",
        "Serbian": "🇷🇸 塞尔维亚语",
        "Slovak": "🇸🇰 斯洛伐克语",
        "Slovenian": "🇸🇮 斯洛文尼亚语",
        "Lithuanian": "🇱🇹 立陶宛语",
        "Latvian": "🇱🇻 拉脱维亚语",
        "Estonian": "🇪🇪 爱沙尼亚语",
        "Belarusian": "🇧🇾 白俄罗斯语",
        "Persian": "🇮🇷 波斯语",
        "Urdu": "🇵🇰 乌尔都语",
        "Bengali": "🇧🇩 孟加拉语",
        "Tamil": "🇮🇳 泰米尔语",
        "Telugu": "🇮🇳 泰卢固语",
        "Swahili": "🇰🇪 斯瓦希里语",
        "Filipino": "🇵🇭 菲律宾语",
        "Afrikaans": "🇿🇦 南非荷兰语",
        "Catalan": "🇪🇸 加泰罗尼亚语",
        "Irish": "🇮🇪 爱尔兰语",
        "Icelandic": "🇮🇸 冰岛语",
    ]

    /// Localized picker label for a stored language name. Case-insensitive so
    /// legacy values like "english" still resolve; unknown/custom text is
    /// returned unchanged.
    static func displayLabel(for name: String) -> String {
        if let label = displayLabels[name] { return label }
        if let hit = displayLabels.first(where: { $0.key.caseInsensitiveCompare(name) == .orderedSame }) {
            return hit.value
        }
        return name
    }

    static var list: [String] { named.map(\.name) }

    /// Sentinel tag for the "Custom…" picker entry. Deliberately not a plausible
    /// language name, so a stored custom language can never collide with it.
    static let customTag = "·custom·"

    /// `NLLanguage` for a preset name (case-insensitive). Nil for custom text.
    static func nlLanguage(named name: String) -> NLLanguage? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return named.first { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }?.language
    }

    /// Where the picker should sit for a stored value: a preset tag if the value
    /// is one of the presets (case-insensitively), otherwise the custom tag with
    /// the value as the custom text. Legacy free-text values keep working.
    static func selection(for stored: String) -> (selection: String, custom: String) {
        if let preset = canonicalPreset(matching: stored) {
            return (preset, "")
        }
        return (customTag, stored)
    }

    /// If `text` names a preset (case-insensitively), returns the canonical
    /// preset name; otherwise nil. Used to snap the picker back when the user
    /// types a preset into the custom field.
    static func canonicalPreset(matching text: String) -> String? {
        named.first { $0.name.caseInsensitiveCompare(text) == .orderedSame }?.name
    }
}
