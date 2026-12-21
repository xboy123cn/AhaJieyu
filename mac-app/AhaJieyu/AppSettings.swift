import SwiftUI

/// User-configurable settings, persisted in UserDefaults — including the
/// per-provider API keys (see the note below on why not the Keychain).
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    @Published var provider: Provider {
        didSet {
            defaults.set(provider.rawValue, forKey: Keys.provider)
            // Swap to the newly-selected provider's OWN base URL so the API key
            // (also per-provider) is never paired with a different provider's
            // host — that would POST one vendor's secret key to another's server.
            baseURL = resolvedBaseURL(for: provider)
        }
    }
    /// Base URL for the CURRENT provider. Backed per-provider (like the API key)
    /// so switching the provider picker swaps the host in lockstep with the key.
    @Published var baseURL: String {
        didSet { defaults.set(baseURL, forKey: baseURLKey(for: provider)) }
    }
    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    /// Thinking / chain-of-thought for OpenAI-compatible hosts (Ollama, Qwen).
    /// Off disables it; On omits the wire fields so the host keeps its default.
    @Published var thinking: ThinkingMode {
        didSet { defaults.set(thinking.rawValue, forKey: Keys.thinking) }
    }
    /// Read-aloud voice id (a `VoiceOption.id`). Defaults to the free, offline
    /// system voice; MiniMax cloud voices are opt-in via Settings.
    @Published var voiceOptionID: String {
        didSet { defaults.set(voiceOptionID, forKey: Keys.voiceOption) }
    }
    /// MiniMax voices fetched from `/v1/get_voice` in Settings. Persisted as
    /// JSON so a stored custom voice id keeps resolving on the next launch.
    @Published var customVoices: [VoiceOption] {
        didSet {
            if let data = try? JSONEncoder().encode(customVoices) {
                defaults.set(data, forKey: Keys.customVoices)
            }
        }
    }
    /// Flip-back language: used only when the input is already in `defaultTarget`.
    /// Storage key stays `nativeLanguage` so existing installs don't remigrate.
    @Published var fallbackLanguage: String {
        didSet { defaults.set(fallbackLanguage, forKey: Keys.nativeLanguage) }
    }
    /// Optional absolute paths for the two CSV files. Empty means the default
    /// location under Application Support. Edited in Settings.
    @Published var cardsCSVPath: String {
        didSet { defaults.set(cardsCSVPath, forKey: Keys.cardsCSVPath) }
    }
    @Published var clipboardCSVPath: String {
        didSet { defaults.set(clipboardCSVPath, forKey: Keys.clipboardCSVPath) }
    }
    /// Default destination. Any language that isn't already this one translates
    /// here; the translation window can override it for one request.
    /// Storage key stays `targetLanguage`.
    @Published var defaultTarget: String {
        didSet { defaults.set(defaultTarget, forKey: Keys.targetLanguage) }
    }
    /// Watch text selected in other apps while the translation panel is open
    /// and auto-translate it. Needs the Accessibility permission. Default on.
    @Published var selectionWatchEnabled: Bool {
        didSet { defaults.set(selectionWatchEnabled, forKey: Keys.selectionWatch) }
    }
    /// Launch at login via SMAppService. Default on for the production build so
    /// the first launch after a DMG drag-install registers the login item;
    /// default off in the Dev build so two copies don't both start.
    @Published var launchAtLogin: Bool {
        didSet { defaults.set(launchAtLogin, forKey: Keys.launchAtLogin) }
    }
    /// Language used by the follow-up tutor: always Chinese, or the target
    /// (foreign) language. Stored as the enum's raw value. Default = target.
    @Published var followUpAnswerLanguage: FollowUpAnswerLanguage {
        didSet { defaults.set(followUpAnswerLanguage.rawValue, forKey: Keys.followUpAnswerLanguage) }
    }
    /// Translation-history retention: keep at most this many newest records.
    /// 0 means unlimited. Applied on every add and whenever the value changes.
    @Published var historyKeepCount: Int {
        didSet {
            defaults.set(historyKeepCount, forKey: Keys.historyKeepCount)
            HistoryStore.shared.pruneIfNeeded()
        }
    }
    /// Translation-history retention: drop records older than this many days.
    /// 0 means unlimited. Combined with keepCount (stricter of the two wins).
    @Published var historyKeepDays: Int {
        didSet {
            defaults.set(historyKeepDays, forKey: Keys.historyKeepDays)
            HistoryStore.shared.pruneIfNeeded()
        }
    }

    private init() {
        // First launch under the renamed bundle id: carry over API keys,
        // provider settings, language prefs and global hotkeys from upstream.
        LegacyDataMigration.migrateUserDefaultsIfNeeded(defaults)
        Self.migrateProviderSlotKeysIfNeeded(defaults)
        let provider = Provider(rawValue: defaults.string(forKey: Keys.provider) ?? "") ?? .deepSeek
        self.provider = provider
        model = defaults.string(forKey: Keys.model) ?? provider.defaultModel
        thinking = ThinkingMode(rawValue: defaults.string(forKey: Keys.thinking) ?? "") ?? .off
        voiceOptionID = defaults.string(forKey: Keys.voiceOption) ?? "systemDefault"
        if let data = defaults.data(forKey: Keys.customVoices),
           let decoded = try? JSONDecoder().decode([VoiceOption].self, from: data) {
            customVoices = decoded
        } else {
            customVoices = []
        }
        cardsCSVPath = defaults.string(forKey: Keys.cardsCSVPath) ?? ""
        clipboardCSVPath = defaults.string(forKey: Keys.clipboardCSVPath) ?? ""
        // Migrate the legacy two-way model (target per Chinese/non-Chinese
        // input) to native/target: the old "when input IS Chinese →" value is
        // the target language, the old "when input is NOT Chinese →" value is
        // the native language. didSet does NOT fire in init, so persist the
        // migrated values explicitly, then retire the legacy keys.
        let legacyTarget = defaults.string(forKey: LegacyKeys.targetWhenChinese)
        let legacyNative = defaults.string(forKey: LegacyKeys.targetWhenOther)
        fallbackLanguage = defaults.string(forKey: Keys.nativeLanguage) ?? legacyNative ?? "Simplified Chinese"
        defaultTarget = defaults.string(forKey: Keys.targetLanguage) ?? legacyTarget ?? "English"
        selectionWatchEnabled = defaults.object(forKey: Keys.selectionWatch) as? Bool ?? true
        launchAtLogin = defaults.object(forKey: Keys.launchAtLogin) as? Bool
            ?? (Bundle.main.bundleIdentifier == "com.aha.jieyu")
        followUpAnswerLanguage = FollowUpAnswerLanguage(
            rawValue: defaults.string(forKey: Keys.followUpAnswerLanguage) ?? ""
        ) ?? .target
        // Defaults to 0 (unlimited) — history is never trimmed unless asked.
        historyKeepCount = defaults.object(forKey: Keys.historyKeepCount) as? Int ?? 0
        historyKeepDays = defaults.object(forKey: Keys.historyKeepDays) as? Int ?? 0
        // Resolve the current provider's base URL, migrating any pre-existing
        // single global value (legacy Keys.baseURL) into the current provider.
        let perProvider = defaults.string(forKey: "baseURL.\(provider.rawValue)") ?? ""
        let legacy = defaults.string(forKey: Keys.baseURL) ?? ""
        baseURL = !perProvider.isEmpty ? perProvider
            : (!legacy.isEmpty ? legacy : provider.defaultBaseURL)
        // didSet does NOT fire for assignments inside init, and resolvedBaseURL(for:)
        // reads the persisted slot — so a migrated legacy global would otherwise be
        // shown in Settings yet never actually used (requests would silently hit the
        // vendor default host). Persist the migrated value into the per-provider slot
        // here, then retire the legacy key. Fresh users keep an empty slot so
        // resolvedBaseURL stays on the live provider default.
        if perProvider.isEmpty && !legacy.isEmpty {
            defaults.set(baseURL, forKey: "baseURL.\(provider.rawValue)")
            defaults.removeObject(forKey: Keys.baseURL)
        }
        // Persist the migrated language values (reads of fallbackLanguage/
        // defaultTarget are only legal after every stored property is set,
        // hence after baseURL above), then retire the legacy keys.
        defaults.set(fallbackLanguage, forKey: Keys.nativeLanguage)
        defaults.set(defaultTarget, forKey: Keys.targetLanguage)
        if legacyTarget != nil || legacyNative != nil {
            defaults.removeObject(forKey: LegacyKeys.targetWhenChinese)
            defaults.removeObject(forKey: LegacyKeys.targetWhenOther)
        }
    }

    // MARK: - Per-provider base URL

    private func baseURLKey(for provider: Provider) -> String { "baseURL.\(provider.rawValue)" }

    /// The stored base URL for a given provider, falling back to its default.
    func resolvedBaseURL(for provider: Provider) -> String {
        let stored = defaults.string(forKey: baseURLKey(for: provider)) ?? ""
        return stored.isEmpty ? provider.defaultBaseURL : stored
    }

    // MARK: - API keys (per provider)
    //
    // Stored in UserDefaults rather than the Keychain: this app is unsigned, so
    // the Keychain can't bind an "Always Allow" grant to a stable code identity
    // and would prompt on every launch. Plaintext-in-prefs is the accepted
    // trade-off for a local personal tool.

    func apiKey(for provider: Provider) -> String {
        // Local providers don't need a secret; hand the shared chat service a
        // non-empty placeholder so it doesn't throw `missingAPIKey`. Ollama
        // ignores the Authorization header entirely.
        if provider == .ollama { return "ollama" }
        return defaults.string(forKey: "apiKey.\(provider.rawValue)") ?? ""
    }

    func setAPIKey(_ key: String, for provider: Provider) {
        defaults.set(key.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "apiKey.\(provider.rawValue)")
    }

    /// Online TTS keys live in their vendor's provider slot. Existing installs
    /// stored MiniMax's key in the old generic-compatible slot (now `.compatible`),
    /// so fall back there when the new `.miniMax` slot is empty.
    func voiceCredentials(alibaba: Bool) -> (key: String, baseURL: String) {
        if alibaba {
            return (apiKey(for: .qwen), resolvedBaseURL(for: .qwen))
        }
        let newKey = apiKey(for: .miniMax)
        if !newKey.isEmpty {
            return (newKey, resolvedBaseURL(for: .miniMax))
        }
        let legacyKey = apiKey(for: .compatible)
        return (legacyKey, legacyKey.isEmpty ? Provider.miniMax.defaultBaseURL : resolvedBaseURL(for: .compatible))
    }

    /// One-time migration when the provider lineup was reshaped: the generic
    /// compatible slot was renamed and Alibaba became "qwen". Move each
    /// provider's stored key/base URL to the new slot so existing installs keep
    /// working, then retire the old keys. Runs before any slot is read.
    private static func migrateProviderSlotKeysIfNeeded(_ defaults: UserDefaults) {
        let moves: [(from: String, to: String)] = [
            ("apiKey.openai-compatible", "apiKey.compatible"),
            ("baseURL.openai-compatible", "baseURL.compatible"),
            ("apiKey.dash-scope", "apiKey.qwen"),
            ("baseURL.dash-scope", "baseURL.qwen"),
        ]
        for move in moves {
            guard let value = defaults.string(forKey: move.from), !value.isEmpty else { continue }
            if defaults.string(forKey: move.to)?.isEmpty ?? true {
                defaults.set(value, forKey: move.to)
            }
            defaults.removeObject(forKey: move.from)
        }
    }

    private enum Keys {
        static let provider = "provider"
        static let baseURL = "baseURL"
        static let model = "model"
        static let thinking = "thinking"
        static let voiceOption = "voiceOption"
        static let customVoices = "customVoices"
        static let cardsCSVPath = "cardsCSVPath"
        static let clipboardCSVPath = "clipboardCSVPath"
        static let nativeLanguage = "nativeLanguage"
        static let targetLanguage = "targetLanguage"
        static let selectionWatch = "selectionWatchEnabled"
        static let launchAtLogin = "launchAtLogin"
        static let followUpAnswerLanguage = "followUpAnswerLanguage"
        static let historyKeepCount = "historyKeepCount"
        static let historyKeepDays = "historyKeepDays"
    }

    /// Pre-rename storage keys, read once for migration in init.
    private enum LegacyKeys {
        static let targetWhenChinese = "targetWhenChinese"
        static let targetWhenOther = "targetWhenOther"
    }
}
