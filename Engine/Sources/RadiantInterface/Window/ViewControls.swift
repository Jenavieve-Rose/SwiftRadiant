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
        // As high as the text in the other corner, so that both are on one line.
        .frame(height: GlassMetrics.controlHeight)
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
