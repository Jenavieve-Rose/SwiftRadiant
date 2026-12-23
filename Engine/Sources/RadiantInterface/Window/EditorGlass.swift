// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// The dark layer that clear glass needs over a bright picture.
///
/// Apple's guidelines ask for 35% under clear glass, but also for a contrast of 4.5:1 for text, which white text over a
/// white wall only has from 55% on (chosen by the owner). Increase Contrast makes it darker still.
private struct DimmingLayer<Outline: Shape>: ViewModifier {
    /// The glass's outline.
    let shape: Outline

    /// Whether Increase Contrast is on.
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.background(.black.opacity(contrast == .increased ? 0.75 : 0.55), in: shape)
    }
}

extension View {
    /// Puts text that floats over the map on clear glass, over a dark layer (chosen by the owner).
    ///
    /// Clear glass is only for the small pieces right over the map. Panels, which have much text, use regular glass, and
    /// the toolbar brings its own.
    ///
    /// - Parameter shape: The glass's outline.
    /// - Returns: The view on glass.
    func clearGlass(in shape: some Shape) -> some View {
        glassEffect(.clear, in: shape).modifier(DimmingLayer(shape: shape))
    }

    /// Makes buttons and menus that float over the map clear glass, with the system's own answer to the pointer.
    ///
    /// - Returns: The controls on glass.
    func clearGlassControl() -> some View {
        buttonStyle(.glass(.clear))
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .modifier(DimmingLayer(shape: .capsule))
            .fixedSize()
    }
}

/// The sizes everything on the glass shares.
///
/// Corners share a centre: each is its parent's less the gap between them, so a panel's 16 points less the 8 inside it
/// make 8. macOS sets the window's corner, and the sizes of its own controls.
enum GlassMetrics {
    /// The gap between the window's edge and what floats on it.
    static let inset: CGFloat = 10

    /// The height that is kept free for the controls at the window's bottom.
    static let controlHeight: CGFloat = 36

    /// A panel's corner.
    static let panelCorner: CGFloat = 16

    /// The gap between a panel's edge and what is in it.
    static let panelPadding: CGFloat = 8

    /// The corner of a row or a field in a panel: the panel's less its padding.
    static let rowCorner: CGFloat = panelCorner - panelPadding

    /// The gap between two pieces of glass.
    static let spacing: CGFloat = 10
}
