// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantEntities
import SwiftUI

/// An entity or a model in the browser: its picture over its name.
struct ItemCell: View {
    /// The picture's width and height.
    private static let size: CGFloat = 60

    /// What it is.
    let item: BrowserItem

    /// Its short name.
    let title: String

    /// The map as it is drawn, which has the picture.
    let scene: MapScene

    /// Whether it is the chosen one.
    let isChosen: Bool

    /// Chooses it.
    let action: () -> Void

    /// The picture, once it is known.
    @State private var thumbnail: ItemThumbnail?

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                picture
                    .frame(width: Self.size, height: Self.size)
                    .background(Color.primary.opacity(0.12))
                    .clipShape(.rect(cornerRadius: 6))
                    .overlay {
                        if isChosen {
                            RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 3)
                        }
                    }
                Text(title)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    // Neighbours begin alike and differ at their ends.
                    .truncationMode(.head)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PanelRowStyle(isChosen: isChosen, padding: 4, height: nil))
        .help(item.name)
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .task(id: item.name) { thumbnail = await scene.thumbnail(of: item) }
    }

    /// The model's picture, or a symbol for what has no model.
    @ViewBuilder private var picture: some View {
        switch thumbnail {
        case .picture(let image): Image(decorative: image, scale: 1).resizable().scaledToFit()
        case .brushes: Image(systemName: "square.3.layers.3d").font(.title)
        case .light: Image(systemName: "lightbulb").font(.title)
        case .box: Image(systemName: "cube").font(.title)
        case nil: Color.clear
        }
    }
}

/// What the chosen entity or model is, with the button that adds it.
struct ItemDetails: View {
    /// The width.
    private static let width: CGFloat = 176

    /// The entity or the model.
    let item: BrowserItem

    /// The window's model.
    let model: MapWindowModel

    /// The map as it is drawn.
    let scene: MapScene

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.name).font(.headline).lineLimit(2).truncationMode(.middle).help(item.name)
            ScrollView {
                Text(help).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .scrollBounceBehavior(.basedOnSize)
            Button(needsBrushes ? "Make of Selection" : "Add to Map") { model.add(item) }
                .buttonStyle(.bordered)
                .buttonSizing(.flexible)
                .disabled(!model.canAdd(item))
                .help(
                    needsBrushes
                        ? "Make this entity of the selected brushes, or drag it onto a brush"
                        : "Add it in the middle of the view, or drag it into the map")
        }
        .frame(width: Self.width)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(item.name)
    }

    /// Whether it is made of brushes.
    private var needsBrushes: Bool { scene.kind(of: item)?.shape == .brush }

    /// What the game's files say about it.
    private var help: String {
        switch item {
        case .entity:
            let help = scene.kind(of: item)?.help ?? ""
            return help.isEmpty ? "The game’s files don’t describe it." : help
        case .model: return "Added as \(scene.kind(of: item)?.name ?? "an entity"), which only shows it."
        }
    }
}
