// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantEntities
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
            IssueCommands(model: model)
        }
        CommandGroup(after: .pasteboard) { CopyCommands(model: model) }
        CommandGroup(before: .toolbar) {
            ViewCommands(model: model, state: model?.state ?? idle, panels: model?.panels ?? idlePanels)
                .disabled(model?.map == nil)
        }
        CommandMenu("Selection") {
            SelectionCommands(model: model, state: model?.state ?? idle).disabled(model?.map == nil)
        }
        CommandMenu("Texture") {
            TextureCommands(tools: model?.map?.scene.tools, panels: model?.panels ?? idlePanels)
                .disabled(model?.map == nil)
        }
        CommandMenu("Entity") { EntityCommands(model: model).disabled(model?.map == nil) }
        CommandMenu("Brush") {
            BrushCommands(
                scene: model?.map?.scene, state: model?.state ?? idle, panels: model?.panels ?? idlePanels)
        }
        if let model, let scene = model.map?.scene, scene.session.profile.features.contains(.patches) {
            CommandMenu("Patch") { PatchCommands(scene: scene, state: model.state, panels: model.panels) }
        }
        CommandMenu("Map") { MapCommands(model: model) }
    }
}

/// The Texture menu's commands.
private struct TextureCommands: View {
    /// The tools of the map in front, or `nil` when there is none.
    let tools: EditorTools?

    /// What the panels show.
    @Bindable var panels: PanelState

    var body: some View {
        Button("Find Textures…", systemImage: "magnifyingglass") { panels.browse(.textures) }
            .keyboardShortcut("f", modifiers: [.command, .option])
        Divider()
        Group {
            Button("Copy Texture", systemImage: "eyedropper") { tools?.keepTexture() }
                .keyboardShortcut("c", modifiers: [.command, .option])
            Button("Apply Current Texture", systemImage: "paintbrush") { tools?.applyKeptTexture() }
                .keyboardShortcut("v", modifiers: [.command, .option])
                .disabled(tools?.currentTexture == nil)
            Divider()
            Button("Fit") { tools?.fitTexture() }
            Menu("Align") { AlignButtons(tools: tools) }
            Button("Rotate 90°") { tools?.turnTexture() }
            Menu("Flip") { TextureFlipButtons(tools: tools) }
            Button("Reset") { tools?.resetTexture() }
        }
        .disabled(tools?.session.settledSelection.isEmpty != false && tools?.session.settledFaces.isEmpty != false)
        Divider()
        Button("Replace…") { panels.isReplacingTexture = true }.disabled(tools?.session.hasObjects != true)
        Toggle("Texture Lock", isOn: locksTextures)
        Toggle("UV Editor", isOn: $panels.showsUV).keyboardShortcut("u", modifiers: [.command, .option])
    }

    /// Whether textures stay in place when what has them moves.
    private var locksTextures: Binding<Bool> {
        Binding {
            tools?.locksTextures ?? true
        } set: {
            tools?.locksTextures = $0
        }
    }
}

/// The Entity menu's commands.
private struct EntityCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    var body: some View {
        let (scene, tools) = (model?.map?.scene, model?.map?.scene.tools)
        Button("Find Entities…", systemImage: "magnifyingglass") { model?.panels.browse(.entities) }
            .keyboardShortcut("e", modifiers: [.command, .option])
        Button("Find Models…") { model?.panels.browse(.models) }.disabled(scene?.catalogs[.models] == nil)
        Button("Find Sounds…") { model?.panels.browse(.sounds) }.disabled(scene?.catalogs[.sounds] == nil)
        Divider()
        let chosen = model?.panels.chosen[.entities].map(BrowserItem.entity)
        Button(chosen.map { "Add \($0.name)" } ?? "Add Entity") { if let chosen { model?.add(chosen) } }
            .disabled(chosen.map { model?.canAdd($0) == true } != true)
        MakeEntityMenu(scene: scene)
        Button("Return to World") { tools?.returnToWorld() }.disabled(tools?.canReturnToWorld != true)
        Divider()
        Button("Connect to Target", systemImage: "scope") {
            tools?.beginConnecting()
            model?.focusMap()
        }
        .keyboardShortcut("k")
        .disabled(tools?.canConnect != true)
        Button("Select Targets") { tools?.selectTargets() }.disabled(tools?.canConnect != true)
    }
}

/// The Selection menu's commands.
private struct SelectionCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    /// How its map is seen.
    let state: ViewState

    var body: some View {
        let session = model?.map?.session
        Button("Select All Objects") { change { $0.session.selectAll() } }
            .disabled(session?.hasObjects != true)
        Button("Deselect All") { change { $0.session.selection = [] } }
            .keyboardShortcut("a", modifiers: [.command, .shift])
            .disabled(hasNothing)
        Button("Invert Selection") { change { $0.session.invertSelection() } }
            .disabled(session?.hasObjects != true)
        Divider()
        if let scene = model?.map?.scene {
            Button("Select Touching") { change { $0.tools.selectTouching(in: $0.shapes) } }
                .disabled(session?.settledSelection.isEmpty != false)
            Button("Select Inside") { change { $0.tools.selectInside(in: $0.shapes) } }
                .disabled(session?.settledSelection.isEmpty != false)
            Button("Select Same Texture") { change { $0.tools.selectSameTexture() } }
                .disabled(!scene.tools.canSelectSameTexture)
            Button("Select Same Class") { change { $0.tools.selectSameClass() } }
                .disabled(!scene.tools.canSelectSameClass)
            Divider()
        }
        Menu("Nudge") {
            ForEach(NudgeDirection.allCases, id: \.self) { direction in
                Button(direction.title) { model?.nudge(direction) }
            }
        }
        .disabled(session?.settledSelection.isEmpty != false)
        Divider()
        if let model, let tools = model.map?.scene.tools {
            GroupCommands(tools: tools, panels: model.panels)
            Divider()
        }
        Button("Hide") { change { $0.session.hideSelection() } }
            .keyboardShortcut("h", modifiers: [])
            .disabled(hasNothing)
        Button("Show All") { session?.showAll() }
            .keyboardShortcut("h", modifiers: .shift)
            .disabled(session?.hiddenObjects.isEmpty != false)
        Divider()
        Button("Hide Layer", systemImage: "eye.slash") { session?.closeLayers(hides: true) }
            .disabled(session?.settledSelection.isEmpty != false)
        Button("Lock Layer", systemImage: "lock") { session?.closeLayers(hides: false) }
            .disabled(session?.settledSelection.isEmpty != false)
        Button("Show and Unlock All Layers", systemImage: "eye") { session?.openLayers() }
            .disabled(session?.settledDocument.layers.contains { $0.isHidden || $0.isLocked } != true)
    }

    /// Whether neither objects nor faces are selected.
    private var hasNothing: Bool {
        let session = model?.map?.session
        return session?.settledSelection.isEmpty != false && session?.settledFaces.isEmpty != false
    }

    /// Changes the selection, after a value that is being typed went to what is selected now.
    ///
    /// - Parameter command: Changes the selection of the map in front.
    private func change(_ command: (MapScene) -> Void) {
        guard let model, let scene = model.map?.scene else { return }
        model.panels.finishEditing()
        command(scene)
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
        Toggle("Four Views", isOn: $state.hasFourViews).keyboardShortcut("5")
        Divider()
        Picker("Shading", selection: $state.faceStyle) {
            ForEach(FaceStyle.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        Menu("Show") {
            Toggle("Triggers and Clip", isOn: $state.showsHelpers)
            Toggle("Portals", isOn: showsPortals).disabled(model?.map?.scene.portals.isEmpty != false)
        }
        Divider()
        Toggle("Show Grid", isOn: $state.showsGrid).keyboardShortcut("'")
        Picker("Grid Size", selection: $state.gridStep) {
            ForEach(ViewState.gridSteps, id: \.self) { Text($0, format: .number).tag($0) }
        }
        Button("Smaller Grid") { state.changeGrid(by: -1) }.keyboardShortcut("[", modifiers: [])
            .disabled(!state.hasSmallerGrid)
        Button("Larger Grid") { state.changeGrid(by: 1) }.keyboardShortcut("]", modifiers: [])
            .disabled(!state.hasLargerGrid)
        Divider()
        Toggle("Map", isOn: $panels.showsMap).keyboardShortcut("1", modifiers: [.command, .option])
        Toggle("Inspector", isOn: $panels.showsInspector).keyboardShortcut("2", modifiers: [.command, .option])
        Toggle("Browser", isOn: $panels.showsBrowser).keyboardShortcut("3", modifiers: [.command, .option])
        Toggle("Compile", isOn: $panels.showsCompile)
        Button(panels.hasPanels ? "Hide All Panels" : "Show Panels") { panels.toggleAll() }
        Button("Reset Panel Positions") { panels.places.reset() }.disabled(!panels.places.hasMoved)
        Divider()
        Button("Zoom to Selection") { model?.zoomToSelection() }.keyboardShortcut("z", modifiers: [])
            .disabled(model?.map?.session.hasObjects != true)
        Divider()
    }

    /// Whether the views show the portals of the last compile.
    private var showsPortals: Binding<Bool> {
        Binding {
            model?.map?.scene.showsPortals ?? false
        } set: {
            model?.map?.scene.showsPortals = $0
        }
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
}
