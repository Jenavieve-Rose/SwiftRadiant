// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantEntities
import SwiftUI

/// An entity, a model or a sound in the browser: its picture over its name.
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

    /// Plays the sounds.
    let player: SoundPlayer

    /// Chooses it, and plays a sound or stops it.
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
        .help(help)
        .accessibilityLabel(item.name)
        .accessibilityHint(hint)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .task(id: item.name) { thumbnail = await scene.thumbnail(of: item) }
    }

    /// Whether it is the sound that plays.
    private var isPlaying: Bool { if case .sound(let name) = item { player.playing == name } else { false } }

    /// What a click does that the name doesn't say.
    private var hint: String { if case .sound = item { isPlaying ? "Stops the sound" : "Plays the sound" } else { "" } }

    /// The whole name, and why a sound doesn't play.
    private var help: String { player.broken.contains(item.name) ? "\(item.name)\nIt can’t be played." : item.name }

    /// The model's picture, or a symbol for what has no model.
    @ViewBuilder private var picture: some View {
        switch thumbnail {
        case .picture(let image): Image(decorative: image, scale: 1).resizable().scaledToFit()
        case .brushes: Image(systemName: "square.3.layers.3d").font(.title)
        case .light: Image(systemName: "lightbulb").font(.title)
        case .box: Image(systemName: "cube").font(.title)
        case .sound:
            Image(
                systemName: player.broken.contains(item.name) ? "speaker.slash" : isPlaying ? "stop.fill" : "play.fill"
            )
            .font(.title)
        case nil: Color.clear
        }
    }
}

/// What the chosen entity, model or sound is, with the button that adds it.
struct ItemDetails: View {
    /// The width.
    private static let width: CGFloat = 176

    /// The entity, the model or the sound.
    let item: BrowserItem

    /// The window's model.
    let model: MapWindowModel

    /// The map as it is drawn.
    let scene: MapScene

    /// Plays the sounds.
    let player: SoundPlayer

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.name).font(.headline).lineLimit(2).truncationMode(.middle).help(item.name)
            ScrollView {
                Text(help).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .scrollBounceBehavior(.basedOnSize)
            HStack(spacing: 6) {
                if case .sound(let name) = item { playButton(name) }
                Button(needsBrushes ? "Make of Selection" : "Add to Map") { model.add(item) }
                    .buttonSizing(.flexible)
                    .disabled(!model.canAdd(item))
                    .help(
                        needsBrushes
                            ? "Make this entity of the selected brushes, or drag it onto a brush"
                            : "Add it in the middle of the view, or drag it into the map")
            }
            .buttonStyle(.bordered)
        }
        .frame(width: Self.width)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(item.name)
    }

    /// Makes the button that plays a sound, or stops it.
    ///
    /// - Parameter name: The sound's name.
    /// - Returns: The button.
    private func playButton(_ name: String) -> some View {
        let isPlaying = player.playing == name
        return Button(isPlaying ? "Stop" : "Play", systemImage: isPlaying ? "stop.fill" : "play.fill") {
            if let files = model.map?.files { Task { await player.toggle(name, in: files) } }
        }
        .labelStyle(.iconOnly)
        .disabled(player.broken.contains(name))
        .help(isPlaying ? "Stop the sound" : "Play the sound")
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
        case .sound(let name):
            if player.broken.contains(name) { return "This file can’t be played." }
            guard let speaker = scene.kind(of: item) else { return "The game has no entity that plays any sound." }
            return "Added as \(speaker.name).\n\n\(speaker.help)"
        }
    }
}
