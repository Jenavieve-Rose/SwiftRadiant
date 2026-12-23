// SPDX-License-Identifier: GPL-2.0-or-later
public import AppKit
import RadiantEditor

/// Closes windows after asking about unsaved changes.
///
/// SwiftUI's own dialog for this closes the window whatever its buttons do, so a map that couldn't be saved would be
/// lost.
extension MapWindowModel {
    /// Whether closing the window would lose changes.
    var needsSaving: Bool { map?.session.needsSaving == true && !discardsChanges }

    /// Closes the window, unless the user would rather keep it open or the map can't be saved.
    ///
    /// - Parameter window: The model's window.
    func close(_ window: NSWindow) async {
        if await canClose(window) { window.close() }
    }

    /// Asks what to do with unsaved changes, and does it.
    ///
    /// - Parameter window: The model's window.
    /// - Returns: `true` if the window can close now.
    func canClose(_ window: NSWindow) async -> Bool {
        guard needsSaving else { return true }
        guard window.attachedSheet == nil else { return false }
        let alert = NSAlert()
        let name = map?.session.fileURL?.lastPathComponent ?? "Untitled"
        alert.messageText = "Do you want to save the changes made to “\(name)”?"
        alert.informativeText = "Your changes will be lost if you don’t save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        let discard = alert.addButton(withTitle: "Don’t Save")
        discard.hasDestructiveAction = true
        discard.keyEquivalent = "d"
        discard.keyEquivalentModifierMask = .command
        window.makeKeyAndOrderFront(nil)
        switch await alert.beginSheetModal(for: window) {
        case .alertFirstButtonReturn: return await save()
        case .alertThirdButtonReturn:
            discardsChanges = true
            return true
        default: return false
        }
    }
}

/// Asks about every map with unsaved changes before the app quits.
public final class EditorAppDelegate: NSObject, NSApplicationDelegate {
    /// Asks about each map with unsaved changes.
    ///
    /// - Parameter sender: The app.
    /// - Returns: `.terminateLater` while the questions are open, or `.terminateNow` when there is nothing to ask.
    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let open = WindowChrome.ChromeView.all.allObjects.compactMap { view in
            // NSView's window is an unowned reference; AppKit clears it before the window goes.
            unsafe view.window.map { (model: view.model, window: $0) }
        }.filter(\.model.needsSaving)
        guard !open.isEmpty else { return .terminateNow }
        Task {
            for (model, window) in open where await !model.canClose(window) {
                // The app goes on running, so “Don’t Save” of the windows before no longer holds.
                for (model, _) in open { model.discardsChanges = false }
                sender.reply(toApplicationShouldTerminate: false)
                return
            }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
