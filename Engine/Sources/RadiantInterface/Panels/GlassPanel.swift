// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// A piece of glass at the side of the window with a title, a way to close it, and contents that scroll when they must.
struct GlassPanel<Accessory: View, Content: View>: View {
    /// The title.
    let title: LocalizedStringKey

    /// The width, or `nil` for all there is.
    let width: CGFloat?

    /// Closes the panel.
    let close: () -> Void

    /// What stands beside the button that closes the panel.
    @ViewBuilder let accessory: Accessory

    /// The contents, which bring their own padding of ``GlassMetrics/panelPadding``.
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                accessory
                Button("Close", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly)
                    .buttonStyle(PanelButtonStyle())
                    .accessibilityLabel(Text("Close \(Text(title))"))
            }
            .padding(.leading, 8)
            content
        }
        .padding(GlassMetrics.panelPadding)
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
        // The map under the panel must not get clicks between the controls.
        .contentShape(.rect(cornerRadius: GlassMetrics.panelCorner))
        .onTapGesture {}
        // Regular glass, as Apple asks for where there is much text. It follows the system's light or dark look.
        .glassEffect(.regular, in: .rect(cornerRadius: GlassMetrics.panelCorner))
        .containerShape(.rect(cornerRadius: GlassMetrics.panelCorner))
    }
}

extension GlassPanel where Accessory == EmptyView {
    /// Creates a panel with nothing beside the button that closes it.
    ///
    /// - Parameters:
    ///   - title: The title.
    ///   - width: The width.
    ///   - close: Closes the panel.
    ///   - content: The contents.
    init(
        title: LocalizedStringKey, width: CGFloat?, close: @escaping () -> Void, @ViewBuilder content: () -> Content
    ) {
        self.init(title: title, width: width, close: close, accessory: { EmptyView() }, content: content)
    }
}

/// Contents that are as high as they need to be, and scroll when the window is too low for that.
struct FittingScrollView<Content: View>: View {
    /// The contents.
    @ViewBuilder let content: Content

    /// The height of the contents.
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            content.onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: height)
    }
}

/// A small round button in a panel, with a plain fill under the pointer.
struct PanelButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { PanelButtonBody(configuration: configuration) }

    /// The button's look, which follows the pointer.
    private struct PanelButtonBody: View {
        /// The button.
        let configuration: Configuration

        /// Whether the pointer is over the button.
        @State private var isUnderPointer = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 24, height: 24)
                .background(
                    Color.primary.opacity(configuration.isPressed ? 0.28 : isUnderPointer ? 0.12 : 0), in: .circle
                )
                .contentShape(.circle)
                .onHover { isUnderPointer = $0 }
        }
    }
}
