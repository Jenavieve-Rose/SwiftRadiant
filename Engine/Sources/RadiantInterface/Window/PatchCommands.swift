// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGames
import RadiantGeometry
import SwiftUI

/// The Patch menu's commands, for games that have curves.
struct PatchCommands: View {
    /// The numbers offered as how finely a curve is divided, in the map's units.
    private static let subdivisions = [1.0, 2, 4, 8, 16, 32]

    /// The map as it is drawn.
    let scene: MapScene

    /// How the map is seen.
    let state: ViewState

    /// What the panels show, which opens the sheets that ask for numbers.
    let panels: PanelState

    var body: some View {
        let tools = scene.tools
        Menu {
            Button("Sheet…") { panels.isMakingSheet = true }
            ForEach(PatchForm.allCases.filter { $0 != .sheet }, id: \.self) { form in
                Button(form.title) { tools.makePatches(form, along: state.viewAxis) }
            }
        } label: {
            Label {
                Text("New Patch")
            } icon: {
                Image(ownImage: "patch")
            }
        }
        .disabled(!tools.canMakePatches)
        .help("Make a patch of each selected brush, which it fills")
        Divider()
        changes(tools).disabled(!tools.canEditPatches)
    }

    /// The commands that change the selected patches.
    ///
    /// - Parameter tools: The map's tools.
    /// - Returns: The commands.
    @ViewBuilder
    private func changes(_ tools: EditorTools) -> some View {
        Menu("Cap") {
            Button("Round Ends") { tools.capPatches(.ends) }.help("Close the round ends, as of a post")
            Button("Corners") { tools.capPatches(.corners) }
                .help("Fill the corners around the round ends, as of the wall above an arch")
        }
        Button("Thicken…") { panels.isThickening = true }.help("Make a wall of each selected patch")
        Toggle(isOn: isBending(tools)) { EditorTools.Tool.bend.label }.help(EditorTools.Tool.bend.help)
        Divider()
        Menu("Insert") {
            Button("Columns") { tools.insertPoints(.columns) }
            Button("Rows") { tools.insertPoints(.rows) }
        }
        Menu("Remove") {
            Button("Columns") { tools.removePoints(.columns) }
            Button("Rows") { tools.removePoints(.rows) }
        }
        Button("Turn Inside Out") { tools.turnPatchesInsideOut() }
            .help("Show the selected patches from their other side")
        if scene.session.profile.features.contains(.faceSubdivision) {
            Menu("Subdivision") {
                Button("Automatic") { tools.setSetting(.subdivision, to: nil) }
                Divider()
                ForEach(Self.subdivisions, id: \.self) { value in
                    Button(value.formatted()) { tools.setSetting(.subdivision, to: value) }
                }
            }
            .help("Set how finely the game divides the curve. A smaller number is smoother")
        }
    }

    /// Whether the Bend tool is in use.
    ///
    /// - Parameter tools: The map's tools.
    /// - Returns: Whether it is, which can be set.
    private func isBending(_ tools: EditorTools) -> Binding<Bool> {
        Binding {
            tools.tool == .bend
        } set: {
            tools.tool = $0 ? .bend : .select
        }
    }
}

extension PatchForm {
    /// The name in the menu.
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .sheet: "Sheet"
        case .cylinder: "Cylinder"
        case .halfCylinder: "Half Cylinder"
        case .quarterCylinder: "Quarter Cylinder"
        case .cone: "Cone"
        }
    }
}
