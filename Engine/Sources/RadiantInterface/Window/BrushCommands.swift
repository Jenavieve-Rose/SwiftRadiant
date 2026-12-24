// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGeometry
import SwiftUI

/// The Brush menu's commands.
struct BrushCommands: View {
    /// The map as it is drawn, or `nil` while no map is in front.
    let scene: MapScene?

    /// How the map is seen.
    let state: ViewState

    /// What the panels show.
    let panels: PanelState

    var body: some View {
        ToolCommands(tools: scene?.tools)
        Divider()
        FlipButtons(scene: scene, state: state)
        Divider()
        Menu("Shape to Draw") {
            if let tools = scene?.tools { ShapeChoices(tools: tools) }
        }
        .disabled(scene == nil)
        CombineButtons(scene: scene, state: state, panels: panels)
        Divider()
        DetailButtons(tools: scene?.tools)
    }
}

/// The Brush menu's tools of the toolbar, which can be hidden.
private struct ToolCommands: View {
    /// The tools of the map in front, or `nil` when there is none.
    let tools: EditorTools?

    var body: some View {
        ForEach(EditorTools.Tool.mainTools, id: \.self) { tool in
            Toggle(isOn: isChosen(tool)) { tool.label }
                .keyboardShortcut(tool.key.map { KeyboardShortcut($0, modifiers: []) })
        }
        .disabled(tools == nil)
    }

    /// Whether a tool is the chosen one.
    ///
    /// - Parameter tool: The tool.
    /// - Returns: Whether it is chosen, which can be turned on.
    private func isChosen(_ tool: EditorTools.Tool) -> Binding<Bool> {
        Binding {
            tools?.tool == tool
        } set: { _ in
            tools?.tool = tool
        }
    }
}

/// The commands that make other brushes of the selected ones.
struct CombineButtons: View {
    /// The map as it is drawn, or `nil` while no map is in front.
    let scene: MapScene?

    /// How the map is seen.
    let state: ViewState

    /// What the panels show, which opens the sheet for a room's walls.
    let panels: PanelState

    var body: some View {
        let tools = scene?.tools
        Group {
            command("Hollow…", ownImage: "brush.hollow") { panels.isHollowing = true }
                .help("Make a room of each selected brush")
            command("Subtract", ownImage: "brush.subtract") {
                tools?.subtract(sparing: state.showsHelpers ? [] : scene?.helpers ?? [])
            }
            .help("Cut the selected brushes out of everything they touch")
        }
        .disabled(tools?.canHollow != true)
        Group {
            command("Merge", ownImage: "brush.merge") { tools?.merge() }
                .help("Join the selected brushes into one")
            command("Intersect", ownImage: "brush.intersect") { tools?.intersect() }
                .help("Keep only what the selected brushes share")
        }
        .disabled(tools?.canMerge != true)
    }

    /// Makes a button with one of our own symbols.
    ///
    /// - Parameters:
    ///   - title: The command.
    ///   - ownImage: The symbol's name.
    ///   - action: What it does.
    /// - Returns: The button.
    private func command(
        _ title: LocalizedStringKey, ownImage: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(ownImage: ownImage)
            }
        }
    }
}

/// The choice of what the Draw tool draws.
struct ShapeChoices: View {
    /// The numbers of sides that are offered, as far as a shape can have them.
    private static let sides = [2, 3, 4, 5, 6, 8, 10, 12, 16, 20, 24, 32]

    /// The map's tools.
    @Bindable var tools: EditorTools

    var body: some View {
        Picker("Shape", selection: $tools.form) {
            ForEach(BrushForm.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.inline)
        if let range = tools.form.sides {
            Picker(tools.form.sidesTitle, selection: sides(in: range)) {
                ForEach(Self.sides.filter(range.contains), id: \.self) { Text($0, format: .number).tag($0) }
            }
            .pickerStyle(.menu)
        }
    }

    /// The number of sides, brought into the range of the chosen shape.
    ///
    /// - Parameter range: The range.
    /// - Returns: The number, which can be set.
    private func sides(in range: ClosedRange<Int>) -> Binding<Int> {
        Binding {
            min(max(tools.formSides, range.lowerBound), range.upperBound)
        } set: {
            tools.formSides = $0
        }
    }
}

/// The control on the map that chooses the shape while the Draw tool is in use.
struct ShapeControl: View {
    /// The map's tools.
    let tools: EditorTools

    var body: some View {
        Menu {
            ShapeChoices(tools: tools)
        } label: {
            Label {
                Text(tools.form.title)
            } icon: {
                Image(ownImage: "brush.draw")
            }
            .labelStyle(.titleAndIcon)
        }
        .menuStyle(.button)
        .help("Choose the shape that the Draw tool makes")
        .accessibilityLabel("Shape")
        .accessibilityValue(Text(tools.form.title))
        .clearGlassControl()
    }
}

extension BrushForm {
    /// The name in the menus.
    var title: LocalizedStringKey {
        switch self {
        case .box: "Box"
        case .wedge: "Wedge"
        case .cylinder: "Cylinder"
        case .cone: "Cone"
        case .sphere: "Sphere"
        case .arch: "Arch"
        }
    }

    /// What the number of its sides is called.
    var sidesTitle: LocalizedStringKey { self == .arch ? "Blocks" : "Sides" }
}

extension EditorTools.Refusal {
    /// The reason in a few words.
    var title: LocalizedStringResource {
        switch self {
        case .shapes(.brokenBrush): "One of the brushes has no inside"
        case .shapes(.wallsTooThick): "There is no room for walls this thick"
        case .shapes(.wallsTooThin): "The walls need to be thicker"
        case .shapes(.notOneShape), .shapes(.differentTextures): "Together the brushes aren’t one shape without dents"
        case .shapes(.nothingShared): "The brushes don’t overlap"
        case .shapes(.brokenPatch): "A patch needs an odd number of points along each side, from 3 to 31"
        case .differentEntities: "The brushes belong to different entities"
        case .nothingToCut: "The selection overlaps nothing that can be cut"
        case .nothingToCap: "No open round end is left to cap"
        case .tooManyPoints: "A patch can’t have more than 31 points along a side"
        case .tooFewPoints: "A patch needs at least 3 points along a side"
        case .untouchable: "It is in a hidden or locked layer"
        case .tooSmall: "The brush is too small for walls on whole units"
        }
    }
}
