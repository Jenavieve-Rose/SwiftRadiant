// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The panel with everything in the map: its layers, groups, entities and brushes.
struct MapPanel: View {
    /// The panel's width.
    static let width: CGFloat = 268

    /// The window's model.
    let model: MapWindowModel

    /// The map.
    let session: EditorSession

    /// Which rows are open.
    @Bindable var panels: PanelState

    /// What has the keys, or `nil` when it is something outside the panel.
    @FocusState private var focus: Part?

    /// A part of the panel that takes keys.
    private enum Part { case filter, rows }

    var body: some View {
        GlassPanel(title: "Map", width: Self.width) {
            panels.showsMap = false
        } content: {
            content
        }
        // A task runs once the panel is in the window; before that the field can't get the keys.
        .task(id: panels.wantsFilter) {
            guard panels.wantsFilter else { return }
            focus = .filter
            panels.wantsFilter = false
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Map")
    }

    /// The filter, and under it the rows that pass it.
    @ViewBuilder private var content: some View {
        search
        let rows = panels.rows(of: session)
        if rows.isEmpty { Text("Nothing in the map matches.").padding(8) }
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        MapRow(
                            row: row, model: model, session: session, panels: panels,
                            hasKeys: focus == .rows && row.id == panels.currentRow)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: CGFloat(rows.count) * MapRow.height)
            .focusable()
            .focused($focus, equals: .rows)
            .focusEffectDisabled()
            .onKeyPress(phases: [.down, .repeat], action: press)
            .onChange(of: panels.currentRow) { _, row in if let row { reader.scrollTo(row) } }
        }
    }

    /// The field that looks for objects.
    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField("Filter objects", text: $panels.filter, prompt: Text("Filter objects").foregroundStyle(.primary))
                .textFieldStyle(.plain)
                .focused($focus, equals: .filter)
                .accessibilityLabel("Filter objects")
                .onKeyPress(.downArrow) {
                    focus = .rows
                    panels.move(by: panels.currentRow == nil ? 1 : 0, in: session, adds: false)
                    return .handled
                }
                .onKeyPress(.escape) {
                    panels.filter = ""
                    model.focusMap()
                    return .handled
                }
            if !panels.filter.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { panels.filter = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(Color.primary.opacity(0.1), in: .rect(cornerRadius: GlassMetrics.rowCorner))
    }

    /// Answers a key while the rows have the keys.
    ///
    /// - Parameter press: The key.
    /// - Returns: Whether it meant something here.
    private func press(_ press: KeyPress) -> KeyPress.Result {
        let adds = press.modifiers.contains(.shift)
        switch press.key {
        case .downArrow: panels.move(by: 1, in: session, adds: adds)
        case .upArrow: panels.move(by: -1, in: session, adds: adds)
        case .rightArrow: panels.setOpen(true, in: session)
        case .leftArrow: panels.setOpen(false, in: session)
        case .return: model.zoomToSelection()
        case .escape: model.focusMap()
        default: return .ignored
        }
        return .handled
    }
}

/// A row of the Map panel.
private struct MapRow: View {
    /// Every row's height.
    static let height: CGFloat = 28

    /// What the row shows.
    let row: MapTree.Row

    /// The window's model.
    let model: MapWindowModel

    /// The map.
    let session: EditorSession

    /// Which rows are open.
    let panels: PanelState

    /// Whether the arrow keys start from this row now.
    let hasKeys: Bool

    /// Whether the pointer is over the row.
    @State private var isUnderPointer = false

    /// Whether the row's object is selected.
    private var isSelected: Bool { !row.id.isBrushes && session.selection.contains(row.id.object) }

    var body: some View {
        HStack(spacing: 6) {
            disclosure
            Image(systemName: row.symbol).frame(width: 18).accessibilityHidden(true)
            Text(row.title).lineLimit(1).truncationMode(.middle).layoutPriority(1)
            if !row.detail.isEmpty { Text(row.detail).font(.caption).lineLimit(1) }
            Spacer(minLength: 4)
            if let count = row.count { Text(count, format: .number).font(.callout).monospacedDigit() }
            if case .layer(let isHidden, let isLocked) = row.kind {
                LayerButtons(
                    session: session, layer: row.id.object, isHidden: isHidden, isLocked: isLocked,
                    isUnderPointer: isUnderPointer)
            }
        }
        .padding(.leading, CGFloat(row.depth) * 14)
        .padding(.horizontal, 6)
        .frame(height: Self.height)
        .background(
            Color.primary.opacity(isSelected ? 0.24 : isUnderPointer ? 0.1 : 0),
            in: .rect(cornerRadius: GlassMetrics.rowCorner)
        )
        .overlay {
            if hasKeys {
                RoundedRectangle(cornerRadius: GlassMetrics.rowCorner).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .contentShape(.rect)
        .onHover { isUnderPointer = $0 }
        .onTapGesture(count: 2) {
            choose(adds: false)
            model.zoomToSelection()
        }
        .simultaneousGesture(TapGesture().onEnded { choose(adds: false) })
        .simultaneousGesture(TapGesture().modifiers(.shift).onEnded { choose(adds: true) })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(row.detail.isEmpty ? row.title : "\(row.title), \(row.detail)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(adds: false) }
        .accessibilityActions {
            if case .layer(let isHidden, let isLocked) = row.kind {
                Button(isHidden ? "Show Layer" : "Hide Layer") { session.setHidden(!isHidden, layer: row.id.object) }
                Button(isLocked ? "Unlock Layer" : "Lock Layer") { session.setLocked(!isLocked, layer: row.id.object) }
            }
        }
    }

    /// The arrow that opens the row.
    @ViewBuilder private var disclosure: some View {
        if let isOpen = row.isOpen {
            Button(isOpen ? "Close" : "Open", systemImage: "chevron.right") {
                panels.openRows.formSymmetricDifference([row.id])
            }
            .labelStyle(.iconOnly)
            .accessibilityLabel(isOpen ? "Close \(row.title)" : "Open \(row.title)")
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold))
            .rotationEffect(.degrees(isOpen ? 90 : 0))
            .frame(width: 14, height: 24)
            .contentShape(.rect)
            .disabled(!panels.filter.isEmpty)
        } else {
            Color.clear.frame(width: 14, height: 1)
        }
    }

    /// Selects what the row stands for, and gives the keys back to the views, so that they fly.
    ///
    /// - Parameter adds: Whether the rest stays selected.
    private func choose(adds: Bool) {
        panels.choose(row, in: session, adds: adds)
        model.focusMap()
    }
}
