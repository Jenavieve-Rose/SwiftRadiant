// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGames
import RadiantMap
import RadiantRenderer
public import SwiftUI

/// The editor's menus.
///
/// A command that needs a map stays in its menu, dimmed, while none is in front.
public struct EditorCommands: Commands {
    /// The games and the maps that were opened last.
    private let library: GameLibrary

    /// The window in front.
    @FocusedValue(MapWindowModel.self) private var model

    /// What the menus show while no map is in front.
    @State private var idle = ViewState()

    /// Panels for the same.
    @State private var idlePanels = PanelState()

    /// Creates the menus.
    ///
    /// - Parameter library: The games that are set up.
    public init(library: GameLibrary) { self.library = library }

    /// The menus.
    public var body: some Commands {
        CommandGroup(replacing: .newItem) { FileCommands(model: model, library: library) }
        CommandGroup(replacing: .saveItem) { SaveCommands(model: model) }
        CommandGroup(replacing: .undoRedo) { UndoCommands(model: model) }
        CommandGroup(replacing: .textEditing) {
            Button("Find Objects…", systemImage: "magnifyingglass") { model?.panels.findObjects() }
                .keyboardShortcut("f")
                .disabled(model?.map == nil)
        }
        CommandGroup(before: .toolbar) {
            ViewCommands(model: model, state: model?.state ?? idle, panels: model?.panels ?? idlePanels)
                .disabled(model?.map == nil)
        }
        CommandMenu("Selection") { SelectionCommands(model: model).disabled(model?.map == nil) }
    }
}

/// The File menu's commands that open maps.
private struct FileCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    /// The games and the maps that were opened last.
    let library: GameLibrary

    /// Opens windows.
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("New Map", systemImage: "plus") {
            // A new map is for the game of the map in front; without one the start panel asks.
            library.nextNewMap = model?.map?.session.profile.id
            openWindow(id: MapWindow.id)
        }
        .keyboardShortcut("n")
        Button("Open…", systemImage: "arrow.up.right") {
            if let model { model.isChoosingFile = true } else { openWindow(id: MapWindow.id) }
        }
        .keyboardShortcut("o")
        Menu("Open Recent", systemImage: "clock") {
            ForEach(library.recents.entries) { entry in
                Button(library.recents.title(of: entry)) { open(entry.url) }
            }
            Divider()
            Button("Clear Menu") { library.recents.clear() }.disabled(library.recents.entries.isEmpty)
        }
    }

    /// Opens a map in the window in front when that shows the start panel, or in a window of its own.
    ///
    /// - Parameter url: The map's file.
    private func open(_ url: URL) {
        if let model, model.map == nil { model.wantedURL = url } else { openWindow(value: url) }
    }
}

/// The File menu's commands that save.
private struct SaveCommands: View {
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
private struct UndoCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    var body: some View {
        let session = model?.map?.session
        Button(session?.undoName.map { "Undo \($0)" } ?? "Undo", systemImage: "arrow.uturn.backward") {
            if let text { text.undo() } else { session?.undo() }
        }
        .keyboardShortcut("z")
        .disabled(session != nil && session?.undoName == nil)
        Button(session?.redoName.map { "Redo \($0)" } ?? "Redo", systemImage: "arrow.uturn.forward") {
            if let text { text.redo() } else { session?.redo() }
        }
        .keyboardShortcut("z", modifiers: [.command, .shift])
        .disabled(session != nil && session?.redoName == nil)
    }

    /// The undo steps of the field that has the keys, or `nil` when none has.
    private var text: UndoManager? {
        guard let field = NSApplication.shared.keyWindow?.firstResponder as? NSTextView else { return nil }
        return field.undoManager
    }
}

/// The Selection menu's commands.
private struct SelectionCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    var body: some View {
        let session = model?.map?.session
        Button("Select All Objects") { session?.selectAll() }
        Button("Deselect All") { session?.selection = [] }
            .keyboardShortcut("a", modifiers: [.command, .shift])
            .disabled(session?.selection.isEmpty != false)
        Divider()
        Button("Hide Layer", systemImage: "eye.slash") { session?.closeLayers(hides: true) }
            .disabled(session?.selection.isEmpty != false)
        Button("Lock Layer", systemImage: "lock") { session?.closeLayers(hides: false) }
            .disabled(session?.selection.isEmpty != false)
        Button("Show and Unlock All Layers", systemImage: "eye") { session?.openLayers() }
            .disabled(session?.document.layers.contains { $0.isHidden || $0.isLocked } != true)
    }
}

/// The View menu's commands.
private struct ViewCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    /// How the map is seen.
    @Bindable var state: ViewState

    /// Which panels are open.
    @Bindable var panels: PanelState

    var body: some View {
        ForEach(Array(ViewKind.allCases.enumerated()), id: \.element) { index, kind in
            Toggle(kind.title, isOn: isShowing(kind))
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
        }
        Toggle("Four Views", isOn: hasFourViews).keyboardShortcut("5")
        Divider()
        Picker("Shading", selection: $state.faceStyle) {
            ForEach(FaceStyle.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        Menu("Show") { Toggle("Triggers and Clip", isOn: $state.showsHelpers) }
        Divider()
        Toggle("Show Grid", isOn: $state.showsGrid).keyboardShortcut("'")
        Picker("Grid Size", selection: $state.gridStep) {
            ForEach(ViewState.gridSteps, id: \.self) { Text($0, format: .number).tag($0) }
        }
        Button("Smaller Grid") { state.changeGrid(by: -1) }.keyboardShortcut("[", modifiers: [])
        Button("Larger Grid") { state.changeGrid(by: 1) }.keyboardShortcut("]", modifiers: [])
        Divider()
        Toggle("Map", isOn: $panels.showsMap).keyboardShortcut("1", modifiers: [.command, .option])
        Toggle("Inspector", isOn: $panels.showsInspector).keyboardShortcut("2", modifiers: [.command, .option])
        Button(panels.hasPanels ? "Hide All Panels" : "Show Panels") { panels.toggleAll() }
        Divider()
        Button("Zoom to Selection") { model?.zoomToSelection() }.keyboardShortcut("z", modifiers: [])
        Divider()
    }

    /// Whether the view in use shows a side.
    ///
    /// - Parameter kind: The side.
    /// - Returns: Whether it is the one in use, which can be turned on.
    private func isShowing(_ kind: ViewKind) -> Binding<Bool> {
        Binding {
            state.kinds[state.active] == kind
        } set: { _ in
            state.kinds[state.active] = kind
        }
    }

    /// Whether there are four views.
    private var hasFourViews: Binding<Bool> {
        Binding {
            state.arrangement == .four
        } set: { isOn in
            state.arrangement = isOn ? .four : .one
        }
    }
}
