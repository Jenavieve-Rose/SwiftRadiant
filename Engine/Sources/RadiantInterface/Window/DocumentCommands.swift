// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGames
import SwiftUI

/// The File menu's commands that open maps.
struct FileCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    /// The games and the maps that were opened last.
    let library: GameLibrary

    /// Opens windows.
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("New Map", systemImage: "plus") {
            // A new map is for the game of the map in front; without one the welcome window asks.
            library.nextNewMap = model?.map?.session.profile.id
            openWindow(id: library.nextNewMap == nil ? WelcomeWindow.id : MapWindow.id)
        }
        .keyboardShortcut("n")
        Button("Open…", systemImage: "arrow.up.right") {
            if let model {
                model.isChoosingFile = true
            } else {
                openWindow(id: WelcomeWindow.id)
                library.isChoosingMap = true
            }
        }
        .keyboardShortcut("o")
        Menu("Open Recent", systemImage: "clock") {
            ForEach(library.recents.entries) { entry in
                Button(library.recents.title(of: entry)) {
                    Task { await openWindow(map: entry.url, library: library) }
                }
            }
            Divider()
            Button("Clear Menu") { library.recents.clear() }.disabled(library.recents.entries.isEmpty)
        }
    }
}

/// The File menu's commands that save.
struct SaveCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    var body: some View {
        Button("Close", systemImage: "xmark") {
            guard let window = NSApplication.shared.keyWindow else { return }
            if let model { Task { await model.close(window) } } else { window.performClose(nil) }
        }
        .keyboardShortcut("w")
        Button("Save", systemImage: "square.and.arrow.down") { Task { await model?.save() } }
            .keyboardShortcut("s")
            .disabled(model?.map == nil)
        Button("Save As…", systemImage: "square.and.arrow.down.on.square") { Task { await model?.saveAs() } }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(model?.map == nil)
    }
}

/// The Edit menu's Undo and Redo, which act on the text of a field while one has the keys.
struct UndoCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    var body: some View {
        let session = model?.map?.session
        // While a tool is doing something, they end that.
        let isActing = model?.map?.scene.tools.isActing == true
        Button(session?.undoName.map { "Undo \($0)" } ?? "Undo", systemImage: "arrow.uturn.backward") {
            if let text { text.undo() } else { model?.undo() }
        }
        .keyboardShortcut("z")
        .disabled(session != nil && session?.undoName == nil && !isActing)
        Button(session?.redoName.map { "Redo \($0)" } ?? "Redo", systemImage: "arrow.uturn.forward") {
            if let text { text.redo() } else { model?.redo() }
        }
        .keyboardShortcut("z", modifiers: [.command, .shift])
        .disabled(session != nil && session?.redoName == nil && !isActing)
    }

    /// The undo steps of the field that has the keys, or `nil` when none has.
    private var text: UndoManager? {
        guard let field = NSApplication.shared.keyWindow?.firstResponder as? NSTextView else { return nil }
        return field.undoManager
    }
}

/// The Edit menu's commands beside the system's Cut, Copy, Paste and Delete.
struct CopyCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    var body: some View {
        Button("Paste in Place", systemImage: "document.on.clipboard") { model?.paste(inPlace: true) }
            .keyboardShortcut("v", modifiers: [.command, .shift])
            .disabled(model?.map == nil)
        Button("Duplicate", systemImage: "plus.square.on.square") { model?.duplicate() }
            .keyboardShortcut("d")
            .disabled(model?.map?.session.settledSelection.isEmpty != false)
    }
}
