import AppKit
import Foundation

/// Handles removing this app's local data on uninstall.
///
/// macOS has no system-level uninstall hook: dragging an `.app` to the Trash
/// does not notify it, and deleting the bundle never deletes files kept under
/// `~/Library`. So there are two complementary paths:
/// 1. The Settings "卸载并清除所有数据" action calls `uninstall()`: wipe data,
///    move the app bundle to the Trash, then quit.
/// 2. If the user drags the running app to the Trash directly, `isAppInTrash()`
///    notices on a short timer and wipes data before terminating.
///
/// Limitation (inherent to macOS): if the user quits the app first and only
/// then deletes the bundle, no code of ours can run anymore. That is why the
/// explicit one-click uninstall action exists.
@MainActor
enum UninstallService {
    /// Install location captured at launch, before the bundle can be moved.
    private static var launchBundleURL = Bundle.main.bundleURL

    /// Call once at launch while the app still sits at its install path.
    static func captureIdentity() {
        launchBundleURL = Bundle.main.bundleURL
    }

    /// True when THIS running app's install location has vanished (moved to the
    /// Trash or deleted). Checking the launch path — rather than merely looking
    /// for any app with the same bundle id in the Trash — avoids a false wipe
    /// when an older copy of the app is already sitting in the Trash.
    static func isAppInTrash() -> Bool {
        !FileManager.default.fileExists(atPath: launchBundleURL.path)
    }

    /// Deletes API keys, all preferences, translation history and local CSV
    /// files owned by this bundle id. Does NOT touch CSV files the user moved
    /// to an external folder via Settings, nor other apps' data.
    static func wipeAppData() {
        Speaker.shared.stop()
        try? LoginItemService.setEnabled(false)

        let bundleID = Bundle.main.bundleIdentifier ?? "com.aha.jieyu"
        let defaults = UserDefaults.standard
        defaults.removePersistentDomain(forName: bundleID)
        defaults.synchronize()

        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
        for dir in [appSupport?.appendingPathComponent(bundleID, isDirectory: true),
                    caches?.appendingPathComponent(bundleID, isDirectory: true)] {
            guard let url = dir, fm.fileExists(atPath: url.path) else { continue }
            try? fm.removeItem(at: url)
        }
    }

    /// Wipes data, moves the app bundle to the Trash, then quits.
    /// Returns false if the app could not be moved to the Trash (data is already wiped).
    @discardableResult
    static func uninstall() -> Bool {
        wipeAppData()
        NSWorkspace.shared.recycle([Bundle.main.bundleURL])
        Thread.sleep(forTimeInterval: 0.2)
        let moved = !FileManager.default.fileExists(atPath: Bundle.main.bundleURL.path)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSApp.terminate(nil)
        }
        return moved
    }
}
