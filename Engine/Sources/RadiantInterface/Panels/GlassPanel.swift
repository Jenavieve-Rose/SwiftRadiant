// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// A piece of glass over the map with a title, a way to close it, and contents that scroll when they must.
///
/// The user moves it by its title, and ``PanelState`` keeps track of that.
struct GlassPanel<Accessory: View, Content: View>: View {
    /// Which panel it is, which gives the title and the width.
    let kind: PanelKind

    /// Closes the panel.
    let close: () -> Void

    /// What stands beside the button that closes the panel.
    @ViewBuilder let accessory: Accessory

    /// The contents, which bring their own padding of ``GlassMetrics/panelPadding``.
    @ViewBuilder let content: Content

    /// The panels of the window, or `nil` where a panel can't be moved.
    @Environment(PanelState.self) private var panels: PanelState?

    /// Where the panel is among the others.
    @State private var frame = CGRect.zero

    /// Where the panel was when the drag began, or `nil` when there is none.
    @GestureState private var start: CGRect?

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(kind.title).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                accessory
                Button("Close", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly)
                    .buttonStyle(PanelButtonStyle())
                    .accessibilityLabel(Text("Close \(Text(kind.title))"))
            }
            .padding(.leading, 8)
            .contentShape(.rect)
            .gesture(moving)
            .pointerStyle(start == nil ? .grabIdle : .grabActive)
            content
        }
        .padding(GlassMetrics.panelPadding)
        .frame(maxWidth: kind.width)
        // The map under the panel must not get clicks between the controls.
        .contentShape(.rect(cornerRadius: GlassMetrics.panelCorner))
        .onTapGesture { panels?.raise(kind) }
        // Regular glass, as Apple asks for where there is much text. It follows the system's light or dark look.
        .glassEffect(.regular, in: .rect(cornerRadius: GlassMetrics.panelCorner))
        .containerShape(.rect(cornerRadius: GlassMetrics.panelCorner))
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: PanelLayout.space)
        } action: {
            frame = $0
        }
        // The system can end a drag without a last event.
        .onChange(of: start == nil) { _, hasEnded in if hasEnded { panels?.drop(kind) } }
        // One that is closed by its shortcut meanwhile gets no last event either.
        .onDisappear { panels?.drop(kind) }
    }

    /// Moves the panel with the pointer.
    private var moving: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: PanelLayout.space)
            .updating($start) { _, start, _ in if start == nil { start = frame } }
            .onChanged { panels?.drag(kind, from: start ?? frame, by: $0.translation) }
    }
}

extension GlassPanel where Accessory == EmptyView {
    /// Creates a panel with nothing beside the button that closes it.
    ///
    /// - Parameters:
    ///   - kind: Which panel it is.
    ///   - close: Closes the panel.
    ///   - content: The contents.
    init(kind: PanelKind, close: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.init(kind: kind, close: close, accessory: { EmptyView() }, content: content)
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
