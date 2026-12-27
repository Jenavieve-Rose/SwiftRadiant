// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantEntities
import RadiantGames
import RadiantGeometry
import SwiftUI

/// The text at the bottom: what is selected and how large it is, or how far the textures are.
struct StatusText: View {
    /// The window's state.
    let model: MapWindowModel

    /// The map.
    let map: MapWindowModel.OpenMap

    /// How the map is seen.
    let state: ViewState

    /// What the panels show.
    let panels: PanelState

    var body: some View {
        content.onChange(of: map.scene.tools.refusal) { _, refusal in
            if let refusal { AccessibilityNotification.Announcement(String(localized: refusal.title)).post() }
        }
    }

    /// What counts most at the moment.
    @ViewBuilder private var content: some View {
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
        } else if let refusal = map.scene.tools.refusal {
            warning(Text(refusal.title))
        } else if !map.scene.tools.slidingWalls.isEmpty {
            slidingNotice
        } else if let point = map.scene.leakPoint, let count = map.scene.leak?.points.count {
            leakSteps(point, of: count)
        } else if !map.session.settledFaces.isEmpty {
            let facts = FaceFacts(map.scene.tools)
            text("**\(facts.title)**  \(facts.texture?.value ?? "Several Textures")")
        } else if !map.session.settledSelection.isEmpty {
            HStack(spacing: GlassMetrics.spacing) {
                onGlass {
                    SelectionTitle(session: map.session)
                    SelectionSize(scene: map.scene)
                    if let group = map.scene.tools.openGroupName { Text("in \(group)") }
                }
                actions
            }
        } else if let group = map.scene.tools.openGroupName {
            text("Inside **\(group)**  ·  **Escape** leaves the group")
        }
    }

    /// Makes the buttons that walk along a leak.
    ///
    /// - Parameters:
    ///   - point: The position of the point where the viewer is.
    ///   - count: The number of points.
    /// - Returns: The buttons.
    private func leakSteps(_ point: Int, of count: Int) -> some View {
        HStack(spacing: GlassMetrics.spacing) {
            onGlass { Text("**Leak**  Point \(point + 1) of \(count)") }
            Button("Back") { model.goToLeakPoint(-1) }.disabled(point == 0).clearGlassControl()
            Button("Next Point") { model.goToLeakPoint(1) }.disabled(point == count - 1).clearGlassControl()
            Button("Done") { map.scene.leakPoint = nil }.clearGlassControl()
        }
    }

    /// What can be done with the selection, which the menu bar has too.
    private var actions: some View {
        Menu("Actions", systemImage: "ellipsis") {
            CombineButtons(scene: map.scene, state: state, panels: panels)
            Divider()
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
        return warning(Text(title)).help(
            """
            This map’s texture format can’t hold a texture in place on a wall that faces two directions alike. \
            The marks show where. The walls themselves are right.
            """)
    }

    /// Puts a warning on glass.
    ///
    /// - Parameter text: The text.
    /// - Returns: The text with a sign.
    private func warning(_ text: Text) -> some View {
        onGlass {
            Label {
                text
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
            }
        }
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
