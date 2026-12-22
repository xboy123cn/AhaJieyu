import AppKit
import KeyboardShortcuts

/// Handles the custom URL scheme. `application(_:open:)` is the most reliable
/// hook for scheme activation in a menu-bar (LSUIElement) app.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// When xcodebuild runs the app-hosted test bundle, it launches this app as
    /// a test host and injects the tests. Registering global hotkeys here makes
    /// KeyboardShortcuts prompt for the Accessibility permission, which blocks
    /// the main thread and makes the test runner hang before it can connect.
    /// Skip host-only setup in that case; the production app is unaffected.
    private var isRunningAsTestHost: Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return true }
        if NSClassFromString("XCTest") != nil { return true }
        if NSClassFromString("SwiftTesting") != nil { return true }
        return false
    }

    /// Watches for the app bundle being dragged to the Trash while running.
    private var trashWatchTimer: Timer?

    func applicationDidFinishLaunching(_: Notification) {
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: iconURL)
        {
            NSApplication.shared.applicationIconImage = icon
        }

        guard !isRunningAsTestHost else { return }

        // One-time migration from the upstream bundle id: force settings init
        // so keys/preferences carry over before the first request, and copy the
        // default CSV files even if their panes haven't been opened yet.
        MainActor.assumeIsolated {
            let settings = AppSettings.shared
            // Register the login item on the first launch of the production
            // build: a DMG drag-install can't add it by itself, so enabling it
            // here makes "install + open once" enough for auto-start at login.
            if settings.launchAtLogin && LoginItemService.isProductionBuild {
                try? LoginItemService.setEnabled(true)
            }
            // Opens the new store and imports legacy history rows at launch,
            // rather than waiting for the first translation.
            _ = HistoryStore.shared
        }
        LegacyDataMigration.migrateDefaultCSV(named: "vocab-cards.csv")
        LegacyDataMigration.migrateDefaultCSV(named: "clipboard-phrases.csv")

        // Global hotkey for "New Translation…". The handler runs on the main
        // thread; assumeIsolated lets us call into the @MainActor AppModel without
        // hopping a runloop (so the window appears on the same keypress).
        KeyboardShortcuts.onKeyUp(for: .newTranslation) {
            MainActor.assumeIsolated {
                AppModel.shared.newTranslation()
            }
        }

        KeyboardShortcuts.onKeyUp(for: .ocrScreenText) {
            MainActor.assumeIsolated {
                AppModel.shared.captureScreenText()
            }
        }

        // If the running app is dragged to the Trash, wipe API keys and local
        // history before quitting. Gives a few seconds of grace after launch.
        UninstallService.captureIdentity()
        trashWatchTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard UninstallService.isAppInTrash() else { return }
                self?.trashWatchTimer?.invalidate()
                self?.trashWatchTimer = nil
                UninstallService.wipeAppData()
                NSApp.terminate(nil)
            }
        }
    }

    func application(_: NSApplication, open urls: [URL]) {
        let clipboard = NSPasteboard.general.string(forType: .string)
        for url in urls {
            if let request = URLRouter.parse(url, clipboard: clipboard) {
                AppModel.shared.handle(request)
                break
            }
        }
    }
}
