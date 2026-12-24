// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantMap
import SwiftUI

/// A row of the Map panel.
struct MapRow: View {
    /// Every row's height.
    static let height: CGFloat = 28

    /// What the row shows.
    let row: MapTree.Row

    /// The window's model.
    let model: MapWindowModel

    /// The map.
    let session: EditorSession

    /// The map's tools.
    let tools: EditorTools

    /// Which rows are open.
    let panels: PanelState

    /// Whether the arrow keys start from this row now.
    let hasKeys: Bool

    /// Whether the pointer is over the row.
    @State private var isUnderPointer = false

    /// Whether the row's object is selected.
    private var isSelected: Bool {
        guard !row.id.isBrushes else { return false }
        return row.kind == .group
            ? tools.selectedGroups.contains { $0.id == row.id.object } : session.selection.contains(row.id.object)
    }

    /// Whether the row's name is being typed.
    private var isRenaming: Bool { !row.id.isBrushes && panels.renaming == row.id.object }

    var body: some View {
        HStack(spacing: 6) {
            disclosure
            Image(systemName: row.symbol).frame(width: 18).accessibilityHidden(true)
            if isRenaming {
                RenameField(name: row.title, panels: panels, end: endRenaming)
            } else {
                Text(row.title).lineLimit(1).truncationMode(.middle).layoutPriority(1)
            }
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
        .contextMenu { RowMenu(row: row, tools: tools, panels: panels, prepare: prepare) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(row.detail.isEmpty ? row.title : "\(row.title), \(row.detail)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(adds: false) }
        .accessibilityActions {
            if case .layer(let isHidden, let isLocked) = row.kind {
                Button(isHidden ? "Show Layer" : "Hide Layer") { session.setHidden(!isHidden, layer: row.id.object) }
                Button(isLocked ? "Unlock Layer" : "Lock Layer") { session.setLocked(!isLocked, layer: row.id.object) }
            }
            if canRename { Button("Rename") { panels.startRenaming(row.id.object, in: session) } }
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

    /// Whether the row's object has a name of its own.
    private var canRename: Bool {
        switch row.kind {
        case .layer: row.id.object != session.document.world?.id
        case .group: true
        default: false
        }
    }

    /// Selects the row's object, unless it is part of what is selected, before a command of its menu.
    private func prepare() {
        if !isSelected { choose(adds: false) }
    }

    /// Takes the name that was typed, and gives the keys back to the views.
    ///
    /// - Parameter name: The name, or `nil` to leave the old one.
    private func endRenaming(_ name: String?) {
        guard panels.renaming == row.id.object else { return }
        panels.unfinishedEdit = nil
        if let name, !tools.rename(row.id.object, to: name) { NSSound.beep() }
        panels.renaming = nil
        model.focusMap()
    }
}

/// The field for a new name in a layer's or a group's row.
private struct RenameField: View {
    /// The old name.
    let name: String

    /// The window's panels, which know the field that is being changed.
    let panels: PanelState

    /// Called once with the new name, or with `nil` to leave the old one.
    let end: (String?) -> Void

    /// What is typed.
    @State private var text = ""

    /// Whether the field has the keys.
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Name", text: $text)
            .textFieldStyle(.roundedBorder)
            .focused($isFocused)
            .onSubmit { end(text) }
            .onKeyPress(.escape) {
                end(nil)
                return .handled
            }
            .onChange(of: isFocused) { wasFocused, _ in if wasFocused { end(text) } }
            .onChange(of: text) { panels.unfinishedEdit = { end(text) } }
            .task {
                text = name
                isFocused = true
            }
    }
}

/// The commands for a row of the Map panel, which the Selection menu has too.
private struct RowMenu: View {
    /// The row.
    let row: MapTree.Row

    /// The map's tools.
    let tools: EditorTools

    /// What the panels show.
    let panels: PanelState

    /// Selects the row's object, unless it is part of what is selected.
    let prepare: () -> Void

    var body: some View {
        let id = row.id.object
        if case .layer(let isHidden, let isLocked) = row.kind {
            NewLayerButton(tools: tools, panels: panels)
            if id != tools.session.document.world?.id {
                Button("Rename") { panels.startRenaming(id, in: tools.session) }
            }
            Divider()
            Button(isHidden ? "Show Layer" : "Hide Layer") { tools.session.setHidden(!isHidden, layer: id) }
            Button(isLocked ? "Unlock Layer" : "Lock Layer") { tools.session.setLocked(!isLocked, layer: id) }
            if id != tools.session.document.world?.id {
                Divider()
                Button("Delete Layer") { tools.removeLayer(id) }
            }
        } else {
            if row.kind == .group {
                Button("Rename") { panels.startRenaming(id, in: tools.session) }
                Button("Ungroup") { perform { tools.ungroupSelection() } }
            } else {
                Button("Group") { perform { tools.groupSelection() } }
            }
            LayerMenu(tools: tools, panels: panels, prepare: prepare)
            Divider()
            Button("Hide") { perform { tools.session.hideSelection() } }
            Button("Delete", role: .destructive) { perform { tools.deleteSelection() } }
        }
    }

    /// Does something with the row's object.
    ///
    /// - Parameter command: What to do with the selection.
    private func perform(_ command: () -> Void) {
        prepare()
        command()
    }
}
