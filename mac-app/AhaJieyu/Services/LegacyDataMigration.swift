import Foundation

/// One-time bridge from the upstream bundle id (`com.iuhoay.lumo`) to the
/// Aha_解语 bundle id. Renaming the app changes the UserDefaults domain and the
/// Application Support folder, so without this the user's API keys, shortcuts,
/// vocabulary CSV, clipboard phrases and translation history would silently
/// disappear on first launch. Every step is additive and best-effort: legacy
/// files are copied (never deleted) and existing new-domain values win.
enum LegacyDataMigration {
    /// Debug builds used `.dev`; release builds used the plain id. Try both,
    /// newest first, so a developer who ran the Debug build keeps its keys.
    static let legacyBundleIDs = ["com.iuhoay.lumo.dev", "com.iuhoay.lumo"]

    private static let migratedDefaultsKey = "ahaDidMigrateFromLumoDefaults"

    /// Copy legacy preference keys into `defaults`, skipping Apple's global
    /// domain entries. Only fills values that are absent in the new domain.
    static func migrateUserDefaultsIfNeeded(_ defaults: UserDefaults) {
        guard !defaults.bool(forKey: migratedDefaultsKey) else { return }
        defer { defaults.set(true, forKey: migratedDefaultsKey) }

        for id in legacyBundleIDs {
            guard let legacy = UserDefaults(suiteName: id) else { continue }
            let entries = legacy.dictionaryRepresentation()
            let appKeys = entries.filter { key, _ in
                !key.hasPrefix("NS") && !key.hasPrefix("Apple") && !key.hasPrefix("com.apple")
            }
            guard !appKeys.isEmpty else { continue }
            for (key, value) in appKeys where defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
            return
        }
    }

    /// Old per-app SwiftData stores, in preference order.
    static func legacyHistoryStoreURLs() -> [URL] {
        legacyBundleIDs.map { id in
            URL.applicationSupportDirectory
                .appending(path: id, directoryHint: .isDirectory)
                .appending(path: "Lumo.store")
        }
    }

    /// Copy a default CSV file (vocab cards / clipboard phrases) into the new
    /// bundle-id folder when the new file doesn't exist yet. User-chosen CSV
    /// paths are untouched — they're already independent of the bundle id.
    static func migrateDefaultCSV(named fileName: String) {
        let fm = FileManager.default
        let newID = Bundle.main.bundleIdentifier ?? "com.aha.jieyu"
        let newDir = URL.applicationSupportDirectory.appending(path: newID, directoryHint: .isDirectory)
        let newURL = newDir.appending(path: fileName)
        guard !fm.fileExists(atPath: newURL.path) else { return }

        for id in legacyBundleIDs {
            let oldURL = URL.applicationSupportDirectory
                .appending(path: id, directoryHint: .isDirectory)
                .appending(path: fileName)
            guard fm.fileExists(atPath: oldURL.path) else { continue }
            do {
                try fm.createDirectory(at: newDir, withIntermediateDirectories: true)
                try fm.copyItem(at: oldURL, to: newURL)
            } catch {
                // Best effort. The legacy file stays in place for manual recovery.
            }
            return
        }
    }
}
