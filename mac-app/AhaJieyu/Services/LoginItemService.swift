import ServiceManagement

/// Manages the macOS login item through `SMAppService` (macOS 13+, no helper
/// app and no Accessibility permission). macOS does not let a drag-to-Applications
/// installer silently add a login item, so the production app registers itself
/// the first time it launches — from the user's perspective, installing and
/// opening it once is enough to have it running at every login.
enum LoginItemService {
    /// Only the released app auto-registers. The Dev build shares the same Mac
    /// with the release build, so two copies should not both start at login.
    static var isProductionBuild: Bool {
        Bundle.main.bundleIdentifier == "com.aha.jieyu"
    }

    /// `.requiresApproval` means macOS wants the user to flip the switch in
    /// System Settings → General → Login Items & Extensions.
    static var needsApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    static func setEnabled(_ enabled: Bool) throws {
        let service = SMAppService.mainApp
        if enabled {
            guard service.status != .enabled else { return }
            try service.register()
        } else {
            guard service.status != .notRegistered else { return }
            try service.unregister()
        }
    }
}
