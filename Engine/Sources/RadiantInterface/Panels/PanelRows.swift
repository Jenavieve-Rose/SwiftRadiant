// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// A row or a cell of a panel that can be chosen.
struct PanelRowStyle: ButtonStyle {
    /// Whether it is the chosen one.
    var isChosen = false

    /// The gap around the contents.
    var padding: CGFloat = 8

    /// The height, or `nil` for that of the contents.
    var height: CGFloat? = 26

    func makeBody(configuration: Configuration) -> some View { Row(style: self, configuration: configuration) }

    /// The row's look, which follows the pointer.
    private struct Row: View {
        /// The style.
        let style: PanelRowStyle

        /// The button.
        let configuration: Configuration

        /// Whether the pointer is over it.
        @State private var isUnderPointer = false

        var body: some View {
            let strength = configuration.isPressed ? 0.28 : style.isChosen ? 0.24 : isUnderPointer ? 0.1 : 0
            configuration.label
                .foregroundStyle(.primary)
                .padding(style.height == nil ? .all : .horizontal, style.padding)
                .frame(height: style.height)
                .background(Color.primary.opacity(strength), in: .rect(cornerRadius: GlassMetrics.rowCorner))
                .contentShape(.rect)
                .onHover { isUnderPointer = $0 }
        }
    }
}

/// A field in a panel that looks for something.
struct SearchField: View {
    /// What it looks for.
    let title: LocalizedStringKey

    /// The words.
    @Binding var text: String

    /// Called when Escape has emptied the field.
    let onEscape: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField(title, text: $text, prompt: Text(title).foregroundStyle(.primary))
                .textFieldStyle(.plain)
                .accessibilityLabel(title)
                .onKeyPress(.escape) {
                    text = ""
                    onEscape()
                    return .handled
                }
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(Color.primary.opacity(0.1), in: .rect(cornerRadius: GlassMetrics.rowCorner))
    }
}
