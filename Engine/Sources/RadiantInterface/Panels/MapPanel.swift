// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The panel with everything in the map: its layers, groups, entities and brushes.
struct MapPanel: View {
    /// The panel's width.
    static let width: CGFloat = 268

    /// The window's model.
    let model: MapWindowModel

    /// The map as it is drawn.
    let scene: MapScene

    /// Which rows are open.
    @Bindable var panels: PanelState

    /// The map.
    private var session: EditorSession { scene.session }

    /// The map's tools.
    private var tools: EditorTools { scene.tools }

    /// What has the keys, or `nil` when it is something outside the panel.
    @FocusState private var focus: Part?

    /// A part of the panel that takes keys.
    private enum Part { case filter, rows }

    var body: some View {
        GlassPanel(title: "Map", width: Self.width) {
            panels.showsMap = false
        } accessory: {
            NewLayerButton(tools: tools, panels: panels)
                .labelStyle(.iconOnly)
                .buttonStyle(PanelButtonStyle())
                .help("Add a layer")
        } content: {
            Picker("Contents", selection: $panels.mapSubject) {
                Text("Objects").tag(MapSubject.objects)
                Text(scene.issues.count == 0 ? "Issues" : "Issues (\(scene.issues.count))").tag(MapSubject.issues)
            }
            .pickerStyle(.segmented)
            .buttonSizing(.flexible)
            .labelsHidden()
            switch panels.mapSubject {
            case .objects: content
            case .issues: IssueRows(model: model, scene: scene, panels: panels)
            }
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
                            row: row, model: model, session: session, tools: tools, panels: panels,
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
        // The rows hear a key before the field in one of them does.
        guard panels.renaming == nil else { return .ignored }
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
