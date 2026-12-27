// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The window's toolbar: the tools, the flips, Play, and the panels.
///
/// It is the system's own, which brings the glass, the drop that flows to the chosen tool, and the menu for what doesn't
/// fit in a narrow window. Every item is a command in the menu bar too.
struct EditorToolbar: ToolbarContent {
    /// The map as it is drawn.
    let scene: MapScene

    /// The map's tools.
    @Bindable var tools: EditorTools

    /// How the map is seen.
    let state: ViewState

    /// Which panels are open.
    @Bindable var panels: PanelState

    /// Plays the map, or `nil` when it can't be compiled yet.
    let play: (() -> Void)?

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Tool", selection: $tools.tool) {
                ForEach(EditorTools.Tool.mainTools, id: \.self) { tool in
                    tool.label.help(tool.help).tag(tool)
                }
            }
            .pickerStyle(.segmented)
            .labelStyle(.iconOnly)
        }
        .visibilityPriority(.high)
        ToolbarSpacer(.fixed, placement: .principal)
        ToolbarItemGroup(placement: .principal) {
            FlipButtons(scene: scene, state: state)
        }
        .visibilityPriority(.low)
        ToolbarItem(placement: .principal) {
            Toggle(isOn: $tools.locksTextures) {
                Label {
                    Text("Texture Lock")
                } icon: {
                    Image(ownImage: "texture.lock")
                }
            }
            .help("Texture Lock: textures stay in place on what is moved or turned")
        }
        .visibilityPriority(.low)
        ToolbarItem(placement: .primaryAction) {
            Button("Play", systemImage: "play.fill") { play?() }
                .help("Play (⌘R): compile the map if it changed, and start the game in it")
                .disabled(play == nil)
        }
        .visibilityPriority(.high)
        ToolbarItemGroup(placement: .primaryAction) {
            Toggle("Map", systemImage: "square.3.layers.3d", isOn: $panels.showsMap)
                .help("Show or hide the Map panel")
            Toggle("Browser", systemImage: "photo.on.rectangle.angled", isOn: $panels.showsBrowser)
                .help("Show or hide the textures, entities and models")
            Toggle("Inspector", systemImage: "slider.horizontal.3", isOn: $panels.showsInspector)
                .help("Show or hide the Inspector")
        }
    }
}

/// The commands that flip what is selected, as the view that was used last shows it.
struct FlipButtons: View {
    /// The map as it is drawn, or `nil` while no map is in front.
    let scene: MapScene?

    /// How the map is seen.
    let state: ViewState

    var body: some View {
        Group {
            Button(
                "Flip Horizontally",
                systemImage: "arrow.trianglehead.left.and.right.righttriangle.left.righttriangle.right"
            ) { flip(isVertical: false) }
            .help("Flip the selection left to right")
            Button("Flip Vertically", systemImage: "arrow.trianglehead.up.and.down.righttriangle.up.righttriangle.down")
            {
                flip(isVertical: true)
            }
            .help("Flip the selection top to bottom")
        }
        .disabled(scene?.session.settledSelection.isEmpty != false)
    }

    /// Flips what is selected.
    ///
    /// - Parameter isVertical: Whether top and bottom change places, and not left and right.
    private func flip(isVertical: Bool) {
        guard let scene else { return }
        scene.tools.flip(state.flipAxis(isVertical: isVertical), of: scene.newestBox())
    }
}

extension EditorTools.Tool {
    /// The tool's name with its symbol.
    var label: some View {
        Label {
            Text(title)
        } icon: {
            switch self {
            case .select: Image(systemName: "cursorarrow")
            case .draw: Image(ownImage: "brush.draw")
            case .clip: Image(ownImage: "brush.clip")
            case .vertices: Image(ownImage: "vertex")
            case .edges: Image(ownImage: "edge")
            case .faces: Image(ownImage: "face")
            case .rotate: Image(systemName: "rotate.3d")
            case .scale: Image(systemName: "scale.3d")
            case .shear: Image(systemName: "skew")
            case .bend: Image(systemName: "arrow.turn.up.right")
            }
        }
    }

    /// The tool's name.
    var title: LocalizedStringKey {
        switch self {
        case .select: "Select"
        case .draw: "Draw"
        case .clip: "Clip"
        case .vertices: "Vertices"
        case .edges: "Edges"
        case .faces: "Faces"
        case .rotate: "Rotate"
        case .scale: "Scale"
        case .shear: "Shear"
        case .bend: "Bend"
        }
    }

    /// The key that chooses the tool, or `nil` for Select, which Escape goes back to, and Bend, which is in a menu.
    var key: KeyEquivalent? {
        switch self {
        case .select, .bend: nil
        case .draw: "b"
        case .clip: "c"
        case .vertices: "v"
        case .edges: "x"
        case .faces: "f"
        case .rotate: "r"
        case .scale: "t"
        case .shear: "g"
        }
    }

    /// What the tool does, for its tooltip.
    var help: LocalizedStringKey {
        switch self {
        case .select: "Select: click an object, drag it to move it, or drag a handle to resize it"
        case .draw: "Draw a brush (B): drag a rectangle, then pull it to its height"
        case .clip: "Clip (C): put down two points, Space switches the side, Return cuts"
        case .vertices: "Vertices (V): drag a corner of a selected brush. Shift-click chooses several"
        case .edges: "Edges (X): drag an edge of a selected brush. Shift-click chooses several"
        case .faces: "Faces (F): click a face to texture it, or drag its wall. Option-click copies the texture"
        case .rotate: "Rotate (R): drag a ring, in steps of 15°. Command turns freely"
        case .scale: "Scale (T): drag a side or a corner. Shift keeps a corner’s proportions"
        case .shear: "Shear (G): drag a side along itself"
        case .bend: "Bend: drag a ring from near the end that is to turn, in steps of 15°. Command turns freely"
        }
    }
}

extension Image {
    /// Makes an image of one of the editor's own symbols, which `Reference/symbols.py` builds.
    ///
    /// - Parameter ownImage: The symbol's name.
    init(ownImage: String) {
        self.init(ownImage, bundle: .module)
    }
}
