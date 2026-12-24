// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// A texture in the browser: its picture over its name.
struct TextureCell: View {
    /// The picture's width and height.
    private static let size: CGFloat = 60

    /// The texture's name.
    let name: String

    /// The map as it is drawn, which has the picture.
    let scene: MapScene

    /// Whether new brushes get this texture.
    let isChosen: Bool

    /// Puts the texture on what is selected.
    let action: () -> Void

    /// The picture or why there is none, once it is known.
    @State private var thumbnail: TextureThumbnail?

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
                Text(name.split(separator: "/").last.map(String.init) ?? name)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PanelRowStyle(isChosen: isChosen, padding: 4, height: nil))
        .help(help)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .task(id: scene.assets == nil ? "" : name) { thumbnail = await scene.thumbnail(ofTexture: name) }
    }

    /// The picture, or a sign that there is none.
    @ViewBuilder private var picture: some View {
        switch thumbnail {
        case .picture(let image, _, _):
            Image(decorative: image, scale: 1).resizable().interpolation(.medium).scaledToFit()
        case .problem: Image(systemName: "photo.badge.exclamationmark").font(.title2)
        case nil: Color.clear
        }
    }

    /// The whole name with the picture's size, or with the reason why there is none.
    private var help: String {
        switch thumbnail {
        case .picture(_, let width, let height): "\(name)\n\(width) × \(height)"
        case .problem(let reason): "\(name)\n\(reason)"
        case nil: name
        }
    }
}
