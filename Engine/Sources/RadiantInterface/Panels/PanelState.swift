// SPDX-License-Identifier: GPL-2.0-or-later
import Observation
import RadiantEditor
import RadiantMap

/// Which panels are open, and what the Map panel shows.
@MainActor
@Observable
final class PanelState {
    /// What the rows were made from.
    private struct Source: Equatable {
        /// The map's version.
        let version: Int

        /// The open rows.
        let open: Set<MapTree.RowID>

        /// The filter.
        let filter: String
    }

    /// Whether the Map panel is open.
    var showsMap = false

    /// Whether the Inspector is open.
    var showsInspector = false

    /// The rows of the Map panel whose contents are shown.
    var openRows: Set<MapTree.RowID> = []

    /// What the Map panel looks for.
    var filter = ""

    /// The row of the Map panel that the arrow keys start from: the one chosen last.
    var currentRow: MapTree.RowID?

    /// Whether the filter field is to get the keys, which it clears once it has them.
    var wantsFilter = false

    /// The panels that were open when they were all hidden.
    @ObservationIgnored private var hidden = (map: true, inspector: true)

    /// The rows that were made last, as a new selection asks for the same again.
    @ObservationIgnored private var made: (source: Source, rows: [MapTree.Row])?

    /// Whether any panel is open.
    var hasPanels: Bool { showsMap || showsInspector }

    /// Hides every panel, or brings back those that were open.
    func toggleAll() {
        if hasPanels {
            hidden = (showsMap, showsInspector)
            (showsMap, showsInspector) = (false, false)
        } else {
            (showsMap, showsInspector) = hidden
        }
    }

    /// Returns the Map panel's rows.
    ///
    /// - Parameter session: The map.
    /// - Returns: The rows from top to bottom.
    func rows(of session: EditorSession) -> [MapTree.Row] {
        let source = Source(version: session.version, open: openRows, filter: filter)
        if let made, made.source == source { return made.rows }
        let rows = MapTree.rows(of: session.document, open: openRows, filter: filter)
        made = (source, rows)
        return rows
    }

    /// Opens the Map panel and puts the keys in its filter field.
    func findObjects() {
        showsMap = true
        wantsFilter = true
    }

    /// Selects what a row stands for: one object, or everything in a layer or a group.
    ///
    /// - Parameters:
    ///   - row: The row.
    ///   - session: The map.
    ///   - adds: Whether the rest stays selected.
    func choose(_ row: MapTree.Row, in session: EditorSession, adds: Bool) {
        let document = session.document
        let id = row.id.object
        let ids: Set<MapDocument.ObjectID> =
            switch row.kind {
            case .layer, .group: MapTree.objects(in: id, of: document)
            case .brushes: Set(document.entities.first { $0.id == id }?.primitives.map(\.id) ?? [])
            case .point, .solid, .brush, .patch, .unknown: [id]
            }
        currentRow = row.id
        session.selection = adds ? session.selection.union(ids) : ids
    }

    /// Chooses the row some steps from the current one, or the first when there is none.
    ///
    /// - Parameters:
    ///   - steps: How many rows down, or up when negative; it stops at the first and the last row.
    ///   - session: The map.
    ///   - adds: Whether the rest stays selected.
    func move(by steps: Int, in session: EditorSession, adds: Bool) {
        let rows = rows(of: session)
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.id == currentRow }
        choose(rows[current.map { min(max($0 + steps, 0), rows.count - 1) } ?? 0], in: session, adds: adds)
    }

    /// Opens or closes the current row, when it has contents and no filter shows them all.
    ///
    /// - Parameters:
    ///   - isOpen: Whether the contents are to be shown.
    ///   - session: The map.
    func setOpen(_ isOpen: Bool, in session: EditorSession) {
        guard filter.isEmpty, let row = rows(of: session).first(where: { $0.id == currentRow }), row.isOpen != nil
        else { return }
        if isOpen { openRows.insert(row.id) } else { openRows.remove(row.id) }
    }
}
