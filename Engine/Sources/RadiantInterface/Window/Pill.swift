// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// The sizes everything on the glass shares.
///
/// Corners share a centre: each is its parent's less the gap between them, so a panel's 16 points less the 8 inside it
/// make 8. macOS sets the window's corner. Pills are capsules, with buttons that are 4 points smaller all round.
enum GlassMetrics {
    /// The gap between the window's edge and what floats on it.
    static let inset: CGFloat = 10

    /// A pill's height.
    static let pillHeight: CGFloat = 44

    /// The gap between a pill's edge and its buttons.
    static let pillPadding: CGFloat = 4

    /// The height of a button in a pill.
    static let buttonHeight: CGFloat = 36

    /// A panel's corner.
    static let panelCorner: CGFloat = 16

    /// The gap between a panel's edge and what is in it.
    static let panelPadding: CGFloat = 8

    /// The corner of a row or a field in a panel: the panel's less its padding.
    static let rowCorner: CGFloat = panelCorner - panelPadding

    /// The corner of the start panel, which stands alone in the middle of the window.
    static let startCorner: CGFloat = 26

    /// The gap between two pieces of glass.
    static let spacing: CGFloat = 10
}

/// A long piece of glass with controls in it, which floats over the map.
struct Pill<Content: View>: View {
    /// The controls.
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 2) { content }
            .padding(.horizontal, GlassMetrics.pillPadding)
            .frame(height: GlassMetrics.pillHeight)
            .glassEffect(.regular, in: .capsule)
    }
}

/// A line between two groups of a pill's controls.
struct PillDivider: View {
    var body: some View {
        Divider().frame(height: 20).padding(.horizontal, 6)
    }
}

/// A button in a pill: a plain fill under the pointer and when it is on, and never glass on glass.
struct PillButtonStyle: ButtonStyle {
    /// A Boolean value that indicates whether what the button stands for is on.
    var isOn = false

    /// A Boolean value that indicates whether the button shows only a symbol, and is round.
    var isRound = true

    func makeBody(configuration: Configuration) -> some View {
        PillButtonBody(configuration: configuration, isOn: isOn, isRound: isRound)
    }

    /// The button's look, which follows the pointer.
    private struct PillButtonBody: View {
        /// The button.
        let configuration: Configuration

        /// Whether what the button stands for is on.
        let isOn: Bool

        /// Whether the button is round.
        let isRound: Bool

        /// Whether the pointer is over the button.
        @State private var isUnderPointer = false

        /// How strong the fill is.
        private var strength: Double {
            if configuration.isPressed { return 0.28 }
            return isOn ? 0.2 : isUnderPointer ? 0.1 : 0
        }

        var body: some View {
            configuration.label
                .font(.system(size: isRound ? 16 : 13, weight: isRound ? .regular : .medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, isRound ? 0 : 12)
                .frame(minWidth: GlassMetrics.buttonHeight, minHeight: GlassMetrics.buttonHeight)
                .background(Color.primary.opacity(strength), in: .capsule)
                .contentShape(.capsule)
                .onHover { isUnderPointer = $0 }
        }
    }
}

/// The text of a menu in a pill: its value and the arrows that say it can be changed.
struct PillMenuLabel: View {
    /// The value.
    let title: String

    /// The symbol before it, or `nil`.
    var systemImage: String?

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
            Text(title)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).accessibilityHidden(
                true)
        }
    }
}

extension View {
    /// Makes a menu look like a pill's button.
    func pillMenu() -> some View {
        menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(PillButtonStyle(isRound: false))
            .fixedSize()
    }
}
