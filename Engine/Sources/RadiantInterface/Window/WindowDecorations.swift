// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// Darkens the map behind the toolbar, so that the title can be read over a bright wall.
///
/// The system does this under a toolbar for contents that scroll, which the map doesn't.
struct ToolbarShade: View {
    /// The toolbar's height.
    let height: CGFloat

    /// Whether Increase Contrast is on.
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let strength = contrast == .increased ? 0.85 : 0.7
        LinearGradient(
            stops: [
                .init(color: .black.opacity(strength), location: 0),
                .init(color: .black.opacity(strength * 0.8), location: 0.5),
                .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom
        )
        .frame(height: height * 1.5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Gives the window's title the file's icon, from which the file can be dragged and its folders opened.
struct DocumentTitle: ViewModifier {
    /// The map's file, or `nil` for a map that was never saved.
    let url: URL?

    func body(content: Content) -> some View {
        if let url { content.navigationDocument(url) } else { content }
    }
}
