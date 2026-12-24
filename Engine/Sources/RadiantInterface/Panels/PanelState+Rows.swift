// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantMap

/// A layer or a group that has a name of its own.
struct NamedContainer: Equatable {
    /// The layer or the group.
    let id: MapDocument.ObjectID

    /// Its name.
    let name: String

    /// Whether it is a layer, and not a group.
    let isLayer: Bool
}

/// The rows of the Map panel: choosing, opening and renaming them.
extension PanelState {
    /// Selects what a row stands for: one object, or everything in a layer or a group.
    ///
    /// The group that an object is in opens, so that it can be moved by itself.
    ///
    /// - Parameters:
    ///   - row: The row.
    ///   - session: The map.
    ///   - adds: Whether the rest stays selected.
    func choose(_ row: MapTree.Row, in session: EditorSession, adds: Bool) {
        finishEditing()
        let document = session.document
        let id = row.id.object
        let ids: Set<MapDocument.ObjectID> =
            switch row.kind {
            case .layer, .group: MapTree.objects(in: id, of: document)
            case .brushes: Set(document.entities.first { $0.id == id }?.primitives.map(\.id) ?? [])
            case .point, .solid, .brush, .patch, .unknown: [id]
            }
        let place =
            switch row.kind {
            case .layer: MapDocument.ObjectID?.none
            case .brushes: id
            case .group, .point, .solid: document.parents[id]
            case .brush, .patch, .unknown: document.entities.first { $0.primitives.contains { $0.id == id } }?.id
            }
        currentRow = row.id
        session.openGroup = document.groups.first { $0.id == place }?.id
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

    /// Opens or closes the kind that the current row of the list of issues belongs to.
    ///
    /// - Parameters:
    ///   - isOpen: Whether its issues are to be shown.
    ///   - list: The issues.
    func setOpen(_ isOpen: Bool, in list: IssueList) {
        guard let row = list.rows.first(where: { $0.id == currentIssue }) else { return }
        currentIssue = .kind(row.kind)
        list.setOpen(isOpen, row.kind)
    }

    /// Shows a layer's or a group's row and lets its name be typed there.
    ///
    /// - Parameters:
    ///   - container: The layer or the group.
    ///   - session: The map.
    func startRenaming(_ container: MapDocument.ObjectID, in session: EditorSession) {
        finishEditing()
        let parents = session.document.parents
        var place = parents[container]
        while let parent = place {
            openRows.insert(MapTree.RowID(parent))
            place = parents[parent]
        }
        filter = ""
        showsMap = true
        mapSubject = .objects
        currentRow = MapTree.RowID(container)
        renaming = container
    }

    /// Returns the layer or the group that Rename in the menu bar is for.
    ///
    /// That is the one whose row was chosen, as long as its contents are what is selected. Otherwise it is the group that
    /// is selected, or else the layer that everything selected is in.
    ///
    /// - Parameter tools: The map's tools.
    /// - Returns: The layer or the group, or `nil` for the default layer, which has no name of its own, and for several.
    func container(of tools: EditorTools) -> NamedContainer? {
        let session = tools.session
        let (document, selection) = (session.settledDocument, session.settledSelection)
        let layers = document.layers.dropFirst().map { NamedContainer(id: $0.id, name: $0.name, isLayer: true) }
        if let row = currentRow, !row.isBrushes, let layer = layers.first(where: { $0.id == row.object }),
            MapTree.objects(in: layer.id, of: document) == selection
        {
            return layer
        }
        if tools.selectedGroups.count == 1, !tools.canGroup, let group = tools.selectedGroups.first {
            return NamedContainer(id: group.id, name: group.name, isLayer: false)
        }
        let holding = document.layers(holding: selection)
        return holding.count == 1 ? layers.first { $0.id == holding[0].id } : nil
    }
}
