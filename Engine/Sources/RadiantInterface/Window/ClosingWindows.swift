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
        guard await canClose(window) else { return }
        map?.compile.stop()
        map?.link.end()
        await map?.autosave?.finish()
        window.close()
    }

    /// Asks what to do with unsaved changes, and does it.
    ///
    /// - Parameter window: The model's window.
    /// - Returns: `true` if the window can close now.
    func canClose(_ window: NSWindow) async -> Bool {
        panels.finishEditing()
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
        case .alertFirstButtonReturn:
            // The map can be edited while it is written.
            guard await save() else { return false }
            return await canClose(window)
        case .alertThirdButtonReturn:
            discardsChanges = true
            return true
        default: return false
        }
    }
}

/// Makes sure that the app starts with a window, and asks about every map with unsaved changes before it quits.
public final class EditorAppDelegate: NSObject, NSApplicationDelegate {
    /// Opens the welcome window when macOS started the app without any.
    ///
    /// Seen after the app was killed several times; it went on until the app was quit normally.
    ///
    /// - Parameter notification: Unused.
    public func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !NSApplication.shared.windows.contains(where: \.isVisible) else { return }
            // The same as a click on the app's icon in the Dock, for which SwiftUI opens the window.
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
        }
    }

    /// The map windows that are open, with their models.
    @MainActor private static var openWindows: [(model: MapWindowModel, window: NSWindow)] {
        WindowChrome.ChromeView.all.allObjects.compactMap { view in
            // NSView's window is an unowned reference; AppKit clears it before the window goes.
            unsafe view.window.map { (model: view.model, window: $0) }
        }
    }

    /// Asks about every map with unsaved changes, until there are none.
    ///
    /// A question blocks only its own window, so the other maps can be edited meanwhile, also those that were asked about.
    ///
    /// - Parameters:
    ///   - models: Returns the open windows' models.
    ///   - ask: Asks about one, and returns whether it can close.
    /// - Returns: `true` if the app can quit without losing anything that the user wants to keep.
    @MainActor static func canQuit(
        of models: () -> [MapWindowModel], ask: (MapWindowModel) async -> Bool
    ) async -> Bool {
        while true {
            let open = models()
            // What is still being typed counts too.
            for model in open { model.panels.finishEditing() }
            guard let model = open.first(where: { $0.needsSaving }) else { return true }
            guard await ask(model) else {
                // The app goes on running, so “Don’t Save” of the windows before no longer holds.
                for model in models() { model.discardsChanges = false }
                return false
            }
        }
    }

    /// Asks about each map with unsaved changes.
    ///
    /// - Parameter sender: The app.
    /// - Returns: `.terminateLater` while the questions are open and the copies are deleted, or `.terminateNow` when no
    ///   map is open.
    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !Self.openWindows.isEmpty else { return .terminateNow }
        Task {
            let canQuit = await Self.canQuit(
                of: { Self.openWindows.map(\.model) },
                ask: { model in
                    guard let window = Self.openWindows.first(where: { $0.model === model })?.window else {
                        return true
                    }
                    return await model.canClose(window)
                })
            if canQuit { await Self.endAutosaves() }
            sender.reply(toApplicationShouldTerminate: canQuit)
        }
        return .terminateLater
    }

    /// Deletes the copies of the open maps, whose changes are saved or not wanted.
    @MainActor private static func endAutosaves() async {
        for (model, _) in openWindows {
            model.map?.link.end()
            await model.map?.autosave?.finish()
        }
    }
}
