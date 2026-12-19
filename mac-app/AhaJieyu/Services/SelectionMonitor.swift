import AppKit

/// Watches the system clipboard while the translation panel is open. When the
/// user COPIES text in another app, it is pasted into the panel and translated
/// immediately. Merely selecting text does nothing — only an explicit copy
/// triggers a translation.
///
/// This deliberately reads NSPasteboard instead of using the Accessibility API:
/// clipboard access needs no permission, so the app never pops an authorization
/// dialog. Monitoring is installed only while the panel is visible and removed
/// as soon as it closes, so the feature is completely inert when the window is
/// closed.
@MainActor
final class SelectionMonitor {
    static let shared = SelectionMonitor()

    private weak var model: AppModel?
    private var pollTimer: Timer?
    /// Clipboard generation we last acted on. Seeded from the current value on
    /// start so text copied BEFORE the panel opened is not re-translated.
    private var lastHandledChangeCount = 0

    // MARK: - Lifecycle (tied to the panel's visibility)

    func start(model: AppModel) {
        self.model = model
        guard pollTimer == nil else { return }
        lastHandledChangeCount = NSPasteboard.general.changeCount
        // RunLoop .common keeps the poll alive while the user interacts with
        // other apps — the whole point of this feature.
        let timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkClipboard() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        model = nil
    }

    // MARK: - Clipboard capture

    private func checkClipboard() {
        guard let model else { return }
        let pasteboard = NSPasteboard.general
        let count = pasteboard.changeCount
        guard count != lastHandledChangeCount else { return }
        lastHandledChangeCount = count

        // Ignore copies made inside our own panel (e.g. copying the translation
        // result) — feeding those back in would loop and change the language.
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier == Bundle.main.bundleIdentifier {
            return
        }
        guard let text = pasteboard.string(forType: .string) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        model.applySelectedText(trimmed)
    }
}
