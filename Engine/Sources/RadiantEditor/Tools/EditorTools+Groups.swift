// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantGeometry
public import RadiantMap

/// The commands for groups, whose objects are selected and moved together.
extension EditorTools {
    /// What the whole groups of the selection were worked out from.
    struct GroupKey: Equatable {
        /// The version of the map.
        let version: Int

        /// The selected objects.
        let selection: Set<MapDocument.ObjectID>

        /// The group that is open.
        let openGroup: MapDocument.ObjectID?
    }

    /// Which objects of the map a click selects together now.
    var units: SelectionUnits { SelectionUnits(session.document, openGroup: session.openGroup) }

    /// The groups of which everything is selected, without those inside them.
    ///
    /// The steps of a drag don't change them.
    public var selectedGroups: [MapDocument.Group] {
        let selection = session.settledSelection
        guard !selection.isEmpty else { return [] }
        let key = GroupKey(version: session.settledVersion, selection: selection, openGroup: session.openGroup)
        if let knownGroups, knownGroups.key == key { return knownGroups.groups }
        let document = session.settledDocument
        let whole = SelectionUnits(document, openGroup: session.openGroup).wholeGroups(in: selection)
        let groups = whole.isEmpty ? [] : document.groups.filter { whole.contains($0.id) }
        knownGroups = (key, groups)
        return groups
    }

    // MARK: Grouping

    /// Whether something is selected that isn't one group already.
    public var canGroup: Bool {
        let selection = session.settledSelection
        guard !selection.isEmpty else { return false }
        let groups = selectedGroups
        guard groups.count == 1 else { return true }
        return SelectionUnits(session.settledDocument, openGroup: session.openGroup).folded(selection).count > 1
    }

    /// Makes a group of what is selected.
    ///
    /// Groups that are selected as wholes stay groups inside it. Of an entity such as a door, all of it comes along.
    public func groupSelection() {
        cancel()
        guard canGroup else { return }
        let chosen = units.folded(session.selection)
        var group = MapDocument.ObjectID?.none
        try? session.edit("Group") { document throws(MapEditError) in
            let name = Self.freeName("Group", among: document.groups.map(\.name))
            group = try document.addGroup(named: name, of: chosen)
        }
        if let group { session.selection = units.objects(of: [group]) }
    }

    /// Whether a whole group is selected.
    public var canUngroup: Bool { !selectedGroups.isEmpty }

    /// Takes the selected groups apart.
    ///
    /// What was in them stays selected, and the groups inside them stay groups.
    public func ungroupSelection() {
        cancel()
        let groups = selectedGroups
        guard !groups.isEmpty else { return }
        try? session.edit("Ungroup") { document throws(MapEditError) in
            for group in groups { try document.dissolve(group.id) }
        }
    }

    /// Returns a name with the first number that no other has.
    ///
    /// - Parameters:
    ///   - word: The name without its number.
    ///   - names: The names that are taken.
    /// - Returns: The name, such as “Group 2”.
    static func freeName(_ word: String, among names: [String]) -> String {
        let taken = Set(names)
        var number = 1
        while taken.contains("\(word) \(number)") { number += 1 }
        return "\(word) \(number)"
    }

    // MARK: Going into a group

    /// Opens the group that was clicked, and selects the clicked object in it.
    ///
    /// What is in an open group is selected one by one. Of groups inside each other, one is opened at a time.
    ///
    /// - Parameters:
    ///   - id: The brush, the patch or the entity that was clicked.
    ///   - shapes: The map's shapes.
    /// - Returns: `false` when it is in no closed group. Nothing changes then.
    public func enterGroup(holding id: MapDocument.ObjectID, in shapes: MapShapes) -> Bool {
        guard let owner = shapes[id]?.owner, let group = units.closedGroup(holding: owner) else { return false }
        cancel()
        session.openGroup = group
        let units = units
        session.selection = units.objects(of: [units.key(of: id, ownedBy: owner)])
        return true
    }

    /// Closes the open group and selects it.
    ///
    /// - Returns: `false` when no group is open.
    public func leaveGroup() -> Bool {
        let document = session.document
        guard let group = document.groups.first(where: { $0.id == session.openGroup }) else {
            session.openGroup = nil
            return false
        }
        cancel()
        session.openGroup = document.groups.contains { $0.id == group.parent } ? group.parent : nil
        session.selection = units.objects(of: [group.id])
        return true
    }

    /// The name of the open group, or `nil` when none is open.
    public var openGroupName: String? {
        guard let group = session.openGroup else { return nil }
        return session.settledDocument.groups.first { $0.id == group }?.name
    }

    /// Returns those of some objects that a click there can go through: of each closed group only the first.
    ///
    /// - Parameters:
    ///   - ids: The brushes, patches and entities, the nearest first.
    ///   - shapes: The map's shapes.
    /// - Returns: The objects in the same order.
    public func clickable(_ ids: [MapDocument.ObjectID], in shapes: MapShapes) -> [MapDocument.ObjectID] {
        let units = units
        var seen: Set<MapDocument.ObjectID> = []
        return ids.filter { id in
            seen.insert(shapes[id].flatMap { units.closedGroup(holding: $0.owner) } ?? id).inserted
        }
    }

    /// Returns the group that new objects come into: the open one.
    ///
    /// Without one they come into the default layer, which is shown and unlocked for them.
    ///
    /// - Parameter document: The map they are added to.
    /// - Returns: The group, or `nil`.
    /// - Throws: Never for a map that has a world.
    func groupForNew(in document: inout MapDocument) throws(MapEditError) -> MapDocument.ObjectID? {
        if let group = session.openGroup, document.groups.contains(where: { $0.id == group }),
            document.layers(holding: [group]).allSatisfy({ !$0.isHidden && !$0.isLocked })
        {
            return group
        }
        try document.openDefaultLayer()
        return nil
    }
}
