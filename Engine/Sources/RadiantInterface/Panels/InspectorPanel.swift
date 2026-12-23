// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantEntities
import RadiantGames
import RadiantGeometry
import RadiantMap
import SwiftUI

/// The panel with what is known about the selection, or about the whole map.
struct InspectorPanel: View {
    /// The panel's width.
    static let width: CGFloat = 296

    /// What the panel is about.
    private enum Subject: String, CaseIterable {
        /// The selected objects.
        case object = "Object"

        /// The selected faces.
        case face = "Face"

        /// The whole map.
        case map = "Map"
    }

    /// The window's model.
    let model: MapWindowModel

    /// The map.
    let map: MapWindowModel.OpenMap

    /// Which panels are open.
    let panels: PanelState

    /// What the panel is about.
    @State private var subject = Subject.object

    var body: some View {
        GlassPanel(title: "Inspector", width: Self.width) {
            panels.showsInspector = false
        } content: {
            Picker("Subject", selection: $subject) {
                ForEach(Subject.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .buttonSizing(.flexible)
            .labelsHidden()
            FittingScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch subject {
                    case .object:
                        ObjectDetails(facts: SelectionFacts(map.session), scene: map.scene, focusMap: model.focusMap)
                    case .face: FaceDetails(scene: map.scene, panels: panels)
                    case .map: MapDetails(session: map.session, scene: map.scene, focusMap: model.focusMap)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            }
        }
        // Someone who clicks a face wants to know about the face.
        .onChange(of: map.session.settledFaces.isEmpty, initial: true) { _, isEmpty in
            if !isEmpty {
                subject = .face
            } else if subject == .face, !map.session.settledSelection.isEmpty {
                subject = .object
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
    }
}

/// What the Inspector says about the whole map.
private struct MapDetails: View {
    /// The map.
    let session: EditorSession

    /// The map as it is drawn.
    let scene: MapScene

    /// Gives the keys to the map.
    let focusMap: () -> Void

    var body: some View {
        let counts = MapCounts(session.document)
        ValueRow(title: "Game", value: session.profile.name)
        ValueRow(title: "Brushes", value: counts.brushes.formatted())
        if session.profile.features.contains(.patches) {
            ValueRow(title: "Patches", value: counts.patches.formatted())
        }
        ValueRow(title: "Entities", value: counts.entities.formatted())
        ValueRow(title: "Layers", value: session.document.layers.count.formatted())
        if scene.hasShapes, !scene.shapes.box.isEmpty {
            NumbersRow(title: "Size", names: ["W", "D", "H"], values: scene.shapes.box.size)
        }
        let world = EntityFacts(worldOf: session, catalog: scene.looks?.catalog)
        if !world.isEmpty { EntityDetails(facts: world, tools: scene.tools, focusMap: focusMap) }
    }
}

/// A title with its value at the right.
struct ValueRow: View {
    /// The title.
    let title: LocalizedStringKey

    /// The value.
    let value: String

    var body: some View {
        LabeledContent(title) { Text(value).fontWeight(.medium).textSelection(.enabled) }
            .labeledContentStyle(PanelContentStyle())
    }
}

/// Puts a title at the left and its value at the right, both in the colour that is easy to read on glass.
private struct PanelContentStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline) {
            configuration.label
            Spacer(minLength: 12)
            configuration.content.multilineTextAlignment(.trailing)
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .combine)
    }
}

/// Three numbers side by side, such as a position.
struct NumbersRow: View {
    /// The title above the numbers.
    let title: LocalizedStringKey

    /// The numbers' names.
    let names: [String]

    /// The numbers.
    let values: MapPoint

    /// Writes a number with up to two decimals, and never as minus zero.
    ///
    /// - Parameter value: The number.
    /// - Returns: The text.
    static func text(_ value: Double) -> String {
        // Adding 0 makes minus zero plain.
        ((value * 100).rounded() / 100 + 0).formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    HStack(spacing: 4) {
                        Text(names[index]).font(.caption)
                        Spacer(minLength: 0)
                        Text(Self.text(values[index]))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .textSelection(.enabled)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 26)
                    .background(Color.primary.opacity(0.1), in: .rect(cornerRadius: GlassMetrics.rowCorner))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
