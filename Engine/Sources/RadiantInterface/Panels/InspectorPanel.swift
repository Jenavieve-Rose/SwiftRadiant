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

        /// The whole map.
        case map = "Map"
    }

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
                    case .object: ObjectDetails(facts: SelectionFacts(map.session), scene: map.scene)
                    case .map: MapDetails(session: map.session, scene: map.scene)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
    }
}

/// What the Inspector says about the selected objects.
private struct ObjectDetails: View {
    /// What is selected.
    let facts: SelectionFacts

    /// The map as it is drawn.
    let scene: MapScene

    var body: some View {
        if facts.isEmpty {
            Text("Nothing is selected.")
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(facts.title).font(.headline)
                if let help = entityHelp { Text(help).fixedSize(horizontal: false, vertical: true) }
            }
            let box = scene.selectionBox
            if !box.isEmpty {
                NumbersRow(title: "Position", names: ["X", "Y", "Z"], values: box.minimum)
                NumbersRow(title: "Size", names: ["W", "D", "H"], values: box.size)
            }
            if let kind = facts.brushKind { ValueRow(title: "Kind", value: kind) }
            if let layer = facts.layer { ValueRow(title: "Layer", value: layer) }
            if let owner = facts.owner { ValueRow(title: "Belongs to", value: owner) }
            if let entity = facts.entity { KeysList(entity: entity) }
            if !facts.textures.isEmpty { TextureList(textures: facts.textures, scene: scene) }
        }
    }

    /// The first paragraph of what the game's files say about the one selected entity.
    private var entityHelp: String? {
        guard let entity = facts.entity, let help = scene.looks?.catalog[entity.className]?.help else { return nil }
        let first = help.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init)
        return first?.isEmpty == false ? first : nil
    }
}

/// What the Inspector says about the whole map.
private struct MapDetails: View {
    /// The map.
    let session: EditorSession

    /// The map as it is drawn.
    let scene: MapScene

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
        if let world = session.document.world { KeysList(entity: world) }
    }
}

/// A title with its value at the right.
private struct ValueRow: View {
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
private struct NumbersRow: View {
    /// The title above the numbers.
    let title: LocalizedStringKey

    /// The numbers' names.
    let names: [String]

    /// The numbers.
    let values: MapPoint

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    HStack(spacing: 4) {
                        Text(names[index]).font(.caption)
                        Spacer(minLength: 0)
                        Text(values[index].formatted(.number.precision(.fractionLength(0...2)).grouping(.never)))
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

/// An entity's keys and values.
private struct KeysList: View {
    /// The entity.
    let entity: MapDocument.Entity

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Keys").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
            ForEach(Array(entity.pairs.enumerated()), id: \.offset) { _, pair in
                LabeledContent {
                    Text(pair.value).fontWeight(.medium).textSelection(.enabled)
                } label: {
                    Text(pair.key)
                }
                .labeledContentStyle(PanelContentStyle())
            }
        }
    }
}

/// The textures of the selection, each with its picture and the number of faces that have it.
private struct TextureList: View {
    /// The most textures that are shown.
    private static let limit = 24

    /// The textures.
    let textures: [SelectionFacts.TextureUse]

    /// The map as it is drawn, which has the pictures.
    let scene: MapScene

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Textures").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
            ForEach(textures.prefix(Self.limit)) { TextureRow(use: $0, scene: scene) }
            if textures.count > Self.limit { Text("And \(textures.count - Self.limit) more") }
        }
    }
}

/// One texture of the selection.
private struct TextureRow: View {
    /// The texture and how many faces have it.
    let use: SelectionFacts.TextureUse

    /// The map as it is drawn, which has the picture.
    let scene: MapScene

    /// The picture, once it is there.
    @State private var picture: CGImage?

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Rectangle().fill(.primary.opacity(0.12))
                if let picture {
                    Image(decorative: picture, scale: 1).resizable().interpolation(.medium).scaledToFill()
                }
            }
            .frame(width: 40, height: 40)
            .clipShape(.rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 1) {
                Text(use.name).lineLimit(1).truncationMode(.head).help(use.name)
                Text("\(use.count) faces").font(.callout)
            }
        }
        .accessibilityElement(children: .combine)
        .task(id: use.name) { picture = await scene.picture(ofTexture: use.name) }
    }
}
