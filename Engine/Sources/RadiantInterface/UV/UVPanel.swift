// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGames
import RadiantMap
import SwiftUI

/// The UV editor: the texture with the chosen faces or curves lying on it, to shift, scale and turn there.
///
/// The map changes with each step of a drag. The same numbers are in the Inspector's Face tab, for the keyboard.
struct UVPanel: View {
    /// The panel's width.
    static let width: CGFloat = 296

    /// What the picture is looked up for.
    private struct PictureKey: Equatable {
        /// The texture's name.
        let texture: String?

        /// Whether the game's textures are found.
        let isReady: Bool
    }

    /// What the view was brought to: other faces need another look.
    private struct Subject: Equatable {
        /// The chosen faces.
        let faces: Set<MapFaceID>

        /// The selected objects.
        let selection: Set<MapDocument.ObjectID>

        /// The picture's width and height, which are known only once the game's files were read.
        let pictureSize: SIMD2<Double>?
    }

    /// The window's model.
    let model: MapWindowModel

    /// The map as it is drawn.
    let scene: MapScene

    /// Which panels are open.
    let panels: PanelState

    /// How the picture is seen.
    @State private var state = UVViewState()

    /// The picture.
    @State private var picture: CGImage?

    /// The size of the view of the picture.
    @State private var size = CGSize.zero

    var body: some View {
        let outline = scene.tools.textureOutline
        GlassPanel(title: "UV Editor", width: Self.width) {
            panels.showsUV = false
        } content: {
            if let outline {
                ZStack {
                    UVCanvas(outline: outline, state: state, picture: picture)
                    UVInputView(state: state, tools: scene.tools, viewport: model.viewport)
                }
                .frame(minHeight: 120, maxHeight: 280)
                .clipShape(.rect(cornerRadius: GlassMetrics.rowCorner))
                .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
                .accessibilityElement()
                .accessibilityLabel("Texture \(outline.texture)")
                .accessibilityHint("The Inspector’s Face tab has the same numbers as fields.")
                controls(outline)
            } else {
                Text(emptyText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
        }
        .task(id: PictureKey(texture: outline?.texture, isReady: scene.catalogs[.textures] != nil)) {
            guard let texture = outline?.texture else { return }
            let found = await scene.picture(ofTexture: texture)
            if !Task.isCancelled { picture = found }
        }
        .onChange(of: subject(outline), initial: true) { frame(outline) }
        .onChange(of: size) { old, _ in if old == .zero { frame(outline) } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("UV Editor")
    }

    /// The controls below the picture.
    ///
    /// - Parameter outline: Where the faces and curves lie.
    /// - Returns: The controls.
    private func controls(_ outline: TextureOutline) -> some View {
        HStack {
            Picker("Grid", selection: $state.parts) {
                ForEach(UVViewState.gridParts, id: \.self) { parts in
                    Text(parts == 1 ? "1" : "1/\(parts)").tag(parts)
                }
            }
            .pickerStyle(.menu)
            .fixedSize()
            .help("The part of the picture that a drag goes by. Command goes by single pixels")
            Spacer()
            Button("Zoom to Fit", systemImage: "arrow.up.left.and.down.right.magnifyingglass") { frame(outline) }
                .labelStyle(.iconOnly)
                .buttonStyle(PanelButtonStyle())
                .help("Zoom to Fit")
        }
        .padding(.leading, 8)
    }

    /// What to do when nothing is chosen.
    private var emptyText: LocalizedStringKey {
        scene.session.profile.features.contains(.patches)
            ? "Choose a face with the Faces tool, or select a patch." : "Choose a face with the Faces tool."
    }

    /// Returns what the view should be brought to.
    ///
    /// - Parameter outline: Where the faces and curves lie.
    /// - Returns: What is chosen.
    private func subject(_ outline: TextureOutline?) -> Subject {
        Subject(
            faces: scene.session.faces, selection: scene.session.selection, pictureSize: outline?.pictureSize)
    }

    /// Looks at the faces and curves.
    ///
    /// - Parameter outline: Where they lie, or `nil` when there are none.
    private func frame(_ outline: TextureOutline?) {
        guard let outline, size != .zero else { return }
        state.camera.frame(outline, in: size)
    }
}
