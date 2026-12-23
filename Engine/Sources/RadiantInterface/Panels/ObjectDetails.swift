// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantEntities
import RadiantGames
import RadiantGeometry
import RadiantMap
import SwiftUI

/// What the Inspector says about the selected objects.
struct ObjectDetails: View {
    /// What is selected.
    let facts: SelectionFacts

    /// The map as it is drawn.
    let scene: MapScene

    /// Gives the keys to the map.
    let focusMap: () -> Void

    var body: some View {
        let entities = EntityFacts(scene.session, catalog: scene.looks?.catalog)
        if facts.isEmpty {
            Text("Nothing is selected.")
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(facts.title).font(.headline)
                if let help = help(of: entities) { Text(help).fixedSize(horizontal: false, vertical: true) }
            }
            if !scene.selectionBox.isEmpty { PlaceFields(facts: facts, scene: scene) }
            if let kind = facts.brushKind { ValueRow(title: "Kind", value: kind) }
            if let layer = facts.layer { ValueRow(title: "Layer", value: layer) }
            if let owner = facts.owner { ValueRow(title: "Belongs to", value: owner) }
            if !entities.isEmpty {
                ClassRow(facts: entities, tools: scene.tools)
                EntityDetails(facts: entities, tools: scene.tools, focusMap: focusMap)
            }
            if !facts.textures.isEmpty { TextureList(textures: facts.textures, scene: scene) }
        }
    }

    /// Returns the first paragraph of what the game's files say about the entities' class.
    ///
    /// - Parameter entities: What is known about the entities.
    /// - Returns: The paragraph, or `nil`.
    private func help(of entities: EntityFacts) -> String? {
        guard let help = entities.definition?.help else { return nil }
        let first = help.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init)
        return first?.isEmpty == false ? first : nil
    }
}

/// Where the selection is and how large it is, to type.
private struct PlaceFields: View {
    /// What is selected.
    let facts: SelectionFacts

    /// The map as it is drawn.
    let scene: MapScene

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 4) {
            let place = place
            Text("Position")
            GridRow {
                field(.x, "X", "X position", place.minimum) { scene.tools.setPosition(.x, to: $0, of: newestPlace()) }
                field(.y, "Y", "Y position", place.minimum) { scene.tools.setPosition(.y, to: $0, of: newestPlace()) }
                field(.z, "Z", "Z position", place.minimum) { scene.tools.setPosition(.z, to: $0, of: newestPlace()) }
            }
            if scene.canResize {
                let box = scene.selectionBox
                Text("Size").padding(.top, 4)
                GridRow {
                    field(.x, "W", "Width", box.size) { scene.tools.setSize(.x, to: $0, of: scene.newestBox()) }
                    field(.y, "D", "Depth", box.size) { scene.tools.setSize(.y, to: $0, of: scene.newestBox()) }
                    field(.z, "H", "Height", box.size) { scene.tools.setSize(.z, to: $0, of: scene.newestBox()) }
                }
            }
        }
    }

    /// The place of the one selected entity that has no brushes, or the box around everything.
    private var place: MapBox {
        guard let entity = facts.entity, entity.primitives.isEmpty, let origin = entity.origin else {
            return scene.selectionBox
        }
        return MapBox(minimum: origin, maximum: origin)
    }

    /// Returns ``place`` in the newest map, which a change begins from.
    ///
    /// - Returns: The box.
    private func newestPlace() -> MapBox {
        guard let id = facts.entity?.id, let entity = scene.session.document.entities.first(where: { $0.id == id }),
            entity.primitives.isEmpty, let origin = entity.origin
        else { return scene.newestBox() }
        return MapBox(minimum: origin, maximum: origin)
    }

    /// Makes the field of a number.
    ///
    /// - Parameters:
    ///   - axis: The number's axis.
    ///   - symbol: What stands before it.
    ///   - name: Its name for VoiceOver.
    ///   - values: The numbers of all axes.
    ///   - onChange: Called with a new number.
    /// - Returns: The field.
    private func field(
        _ axis: MapAxis, _ symbol: String, _ name: LocalizedStringKey, _ values: MapPoint,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        NumberField(symbol: symbol, name: name, value: values[axis.rawValue]) { if let value = $0 { onChange(value) } }
    }
}

/// The class of the selected entities, to change.
private struct ClassRow: View {
    /// What is known about the entities.
    let facts: EntityFacts

    /// The map's tools.
    let tools: EditorTools

    var body: some View {
        HStack(spacing: 6) {
            Text("Class").accessibilityHidden(true)
            ValueField(name: Text("Class"), value: facts.className?.value ?? "", prompt: "Mixed") { name in
                let name = name.trimmingCharacters(in: .whitespaces)
                // A name with a quote can't be written, and the old one comes back.
                if !name.isEmpty { try? tools.setKey("classname", to: name, of: facts.ids) }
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
