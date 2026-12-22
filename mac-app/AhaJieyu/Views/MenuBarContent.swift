import AppKit
import KeyboardShortcuts
import SwiftUI

/// Menu shown when clicking the menu-bar icon.
struct MenuBarContent: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Button("新建解语…") {
            model.newTranslation()
        }
        .globalKeyboardShortcut(.newTranslation)

        Divider()

        Button("OCR Screen Text…") {
            model.captureScreenText()
        }
        .globalKeyboardShortcut(.ocrScreenText)
        .disabled(model.isCapturingScreenText)

        Divider()
        Button(String(localized: "About Aha_解语")) {
            NSApplication.shared.activate(ignoringOtherApps: true)
            NSApplication.shared.orderFrontStandardAboutPanel(nil)
        }
        Divider()
        Button("解语历史…") {
            HistoryWindowController.shared.present()
        }
        Button("Settings…") {
            SettingsWindowController.shared.present()
        }
        Divider()
        Button(String(localized: "Quit Aha_解语")) {
            NSApplication.shared.terminate(nil)
        }
    }
}
