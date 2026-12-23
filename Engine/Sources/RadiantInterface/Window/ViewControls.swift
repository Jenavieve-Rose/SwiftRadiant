// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantEntities
import RadiantGames
import RadiantGeometry
import RadiantRenderer
import SwiftUI

/// The controls in a view's corner: which side it shows and how it draws faces, and for the window the grid and one view
/// or four.
struct ViewControls: View {
    /// How the map is seen.
    @Bindable var state: ViewState

    /// The view's position in ``ViewState/kinds``.
    let index: Int

    /// Whether these are the controls that have what counts for the whole window.
    let isFirst: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row
            combined
        }
    }

    /// A control for each setting.
    private var row: some View {
        HStack(spacing: 8) {
            menu("View", value: state.kinds[index].title, systemImage: "video.fill") { kinds }
            if state.kinds[index] == .perspective {
                menu("Shading", value: state.faceStyle.title, systemImage: "circle.lefthalf.filled") { shading }
            }
            if isFirst {
                menu("Grid Size", value: state.gridStep.formatted(), systemImage: "grid") {
                    gridSizes
                    Divider()
                    Toggle("Show Grid", isOn: $state.showsGrid)
                }
                Toggle("Four Views", systemImage: "square.grid.2x2", isOn: $state.hasFourViews)
                    .toggleStyle(.button)
                    .labelStyle(.iconOnly)
                    .help("Show one view or four")
                    .clearGlassControl()
            }
        }
    }

    /// One menu with every setting, for a view that is too narrow for the row.
    private var combined: some View {
        menu("View", value: state.kinds[index].title, systemImage: "video.fill") {
            kinds
            if state.kinds[index] == .perspective {
                Divider()
                shading.pickerStyle(.menu)
            }
            if isFirst {
                Divider()
                gridSizes.pickerStyle(.menu)
                Toggle("Show Grid", isOn: $state.showsGrid)
                Toggle("Four Views", isOn: $state.hasFourViews)
            }
        }
    }

    /// The choice of the side that the view shows.
    private var kinds: some View {
        Picker("View", selection: $state.kinds[index]) {
            ForEach(ViewKind.allCases) { Text($0.title).tag($0) }
        }
    }

    /// The choice of how faces are drawn.
    private var shading: some View {
        Picker("Shading", selection: $state.faceStyle) {
            ForEach(FaceStyle.allCases, id: \.self) { Text($0.title).tag($0) }
        }
    }

    /// The choice of the grid's step.
    private var gridSizes: some View {
        Picker("Grid Size", selection: $state.gridStep) {
            ForEach(ViewState.gridSteps, id: \.self) { Text($0, format: .number).tag($0) }
        }
    }

    /// Makes a menu that shows its value.
    ///
    /// - Parameters:
    ///   - title: What the menu sets.
    ///   - value: Its value.
    ///   - systemImage: Its symbol.
    ///   - content: Its choices.
    /// - Returns: The menu on glass.
    private func menu(
        _ title: LocalizedStringKey, value: String, systemImage: String, @ViewBuilder content: () -> some View
    ) -> some View {
        Menu {
            content().pickerStyle(.inline)
        } label: {
            Label(value, systemImage: systemImage).labelStyle(.titleAndIcon)
        }
        .menuStyle(.button)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .clearGlassControl()
    }
}

/// The text at the bottom: what is selected and how large it is, or how far the textures are.
struct StatusText: View {
    /// The map.
    let map: MapWindowModel.OpenMap

    var body: some View {
        if let problem = map.scene.problem {
            text("The map can’t be drawn. \(problem)")
        } else if let progress = map.scene.progress {
            onGlass {
                ProgressView().controlSize(.small)
                Text(progress.total == 0 ? "Reading the map" : "Textures: \(progress.done) of \(progress.total)")
            }
        } else if let degrees = map.scene.tools.turnedDegrees {
            text("\(degrees.formatted(.number.precision(.fractionLength(0...1))))°")
        } else if map.scene.tools.isPullingHeight {
            text("Move up or down for the height  ·  **Click** to finish")
        } else if map.scene.isEmpty {
            text(
                map.scene.tools.tool == .draw
                    ? "Drag on the grid to draw a brush" : "Press **B**, then drag on the grid to draw a brush")
        } else if map.scene.tools.isConnecting {
            text("Click the entity to act on  ·  **Escape** cancels")
        } else if map.scene.tools.canClip {
            text("**Return** cuts  ·  **Space** keeps the other side  ·  **Shift-Return** keeps both")
        } else if !map.scene.tools.slidingWalls.isEmpty {
            slidingNotice
        } else if !map.session.settledFaces.isEmpty {
            let facts = FaceFacts(map.scene.tools)
            text("**\(facts.title)**  \(facts.texture?.value ?? "Several Textures")")
        } else if !map.session.settledSelection.isEmpty {
            HStack(spacing: GlassMetrics.spacing) {
                onGlass {
                    SelectionTitle(session: map.session)
                    SelectionSize(scene: map.scene)
                }
                actions
            }
        }
    }

    /// What can be done with the selection, which the menu bar has too.
    private var actions: some View {
        Menu("Actions", systemImage: "ellipsis") {
            DetailButtons(tools: map.scene.tools)
            MakeEntityMenu(scene: map.scene)
            Divider()
            Button("Hide", systemImage: "eye.slash") { map.session.hideSelection() }
            Button("Delete", systemImage: "trash", role: .destructive) { map.scene.tools.deleteSelection() }
        }
        .labelStyle(.iconOnly)
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .help("Do something with the selection")
        .clearGlassControl()
    }

    /// Points out walls whose texture couldn't stay in place.
    private var slidingNotice: some View {
        let count = map.scene.tools.slidingWalls.count
        let title: LocalizedStringKey = count == 1 ? "The texture on 1 wall slid" : "The texture on \(count) walls slid"
        return onGlass {
            Label(title, systemImage: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
        }
        .help(
            """
            This map’s texture format can’t hold a texture in place on a wall that faces two directions alike. \
            The marks show where. The walls themselves are right.
            """)
    }

    /// Puts text on glass.
    ///
    /// - Parameter text: The text.
    /// - Returns: The text on glass.
    private func text(_ text: LocalizedStringKey) -> some View { onGlass { Text(text) } }

    /// Puts something short on glass.
    ///
    /// - Parameter content: What to show.
    /// - Returns: It on glass, which doesn't answer to the pointer as nothing here can be clicked.
    private func onGlass(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 8, content: content)
            .monospacedDigit()
            .padding(.horizontal, 14)
            .frame(height: GlassMetrics.controlHeight)
            .clearGlass(in: .capsule)
    }
}

/// What is selected, in a few words.
///
/// It is a view of its own because the size beside it changes at every step of a drag, and this doesn't.
private struct SelectionTitle: View {
    /// The map.
    let session: EditorSession

    var body: some View { Text(SelectionFacts(session).title).bold() }
}

/// The size of what is selected.
private struct SelectionSize: View {
    /// The map as it is drawn.
    let scene: MapScene

    var body: some View {
        let box = scene.selectionBox
        if !box.isEmpty {
            let numbers = (0..<3).map {
                box.size[$0].formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
            }
            Text(numbers.joined(separator: " × "))
        }
    }
}

/// The commands that make brushes detail or structural, in games whose compiler tells them apart.
struct DetailButtons: View {
    /// The map's tools, or `nil` while no map is in front.
    let tools: EditorTools?

    var body: some View {
        if tools?.session.profile.features.contains(.detailBrushes) == true {
            Group {
                Button("Make Detail") { tools?.setDetail(true) }
                    .help("Leave the brushes out of the visibility calculation")
                Button("Make Structural") { tools?.setDetail(false) }
                    .help("Let the brushes block the view")
            }
            .disabled(tools?.canSetDetail != true)
        }
    }
}

/// The menu of the kinds of entities that brushes can become.
struct MakeEntityMenu: View {
    /// The map as it is drawn, or `nil` while no map is in front.
    let scene: MapScene?

    var body: some View {
        Menu("Make Entity") {
            ForEach(scene?.brushClasses ?? [], id: \.name) { kind in
                Button(kind.name) { scene?.tools.makeEntity(kind) }
            }
        }
        .disabled(scene?.tools.canMakeEntity != true)
    }
}

extension FaceStyle {
    /// The name in the menus.
    var title: String {
        switch self {
        case .textured: "Textured"
        case .flat: "Flat"
        case .wireframe: "Wireframe"
        }
    }
}
