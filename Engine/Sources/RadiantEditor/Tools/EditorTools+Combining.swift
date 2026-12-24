// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CSG_MakeHollow, CSG_Merge and CSG_Subtract, id's q3radiant/CSG.CPP
import RadiantGames
public import RadiantGeometry
public import RadiantMap

/// Commands that make other brushes of the selected ones.
extension EditorTools {
    /// Why a command left the map as it was.
    public enum Refusal: Equatable, Sendable {
        /// The brushes can't be combined that way.
        case shapes(CombiningProblem)

        /// The brushes belong to different entities.
        case differentEntities

        /// The selected brushes touch nothing that may be cut.
        case nothingToCut

        /// The selected curves have no round end that is open.
        case nothingToCap

        /// The selected curves have as many points as the compilers read.
        case tooManyPoints

        /// The selected curves have only the three points along a side that they need.
        case tooFewPoints

        /// Everything it would change is in a hidden or locked layer.
        case untouchable

        /// The brush would be gone if its corners were on whole units.
        case tooSmall
    }

    /// Why the last command did nothing, or `nil`.
    ///
    /// It is named until the map or the selection changes.
    public var refusal: Refusal? {
        guard let refused, refused.version == session.version, refused.selection == session.selection else {
            return nil
        }
        return refused.reason
    }

    /// Whether a brush is selected, which ``hollow(thickness:)`` and ``subtract(sparing:)`` need.
    ///
    /// - Complexity: O(*n*) for the map's *n* primitives.
    public var canHollow: Bool { !session.settledDocument.brushes(of: session.settledSelection).isEmpty }

    /// Whether at least two brushes are selected, which ``merge()`` and ``intersect()`` need.
    ///
    /// - Complexity: O(*n*) for the map's *n* primitives.
    public var canMerge: Bool { session.settledDocument.brushes(of: session.settledSelection).count > 1 }

    // MARK: Commands

    /// Makes a room of each selected brush, in one undo step.
    ///
    /// ```swift
    /// if let reason = tools.hollow(thickness: 16) { show(reason) }
    /// ```
    ///
    /// - Parameter thickness: How thick the walls are, in the map's units.
    /// - Returns: Why it can't be done, or `nil` when it was. If one brush is too small for such walls, none is changed.
    @discardableResult
    public func hollow(thickness: Double) -> Refusal? {
        cancel()
        let document = session.document
        let brushes = document.brushes(of: session.selection)
        guard !brushes.isEmpty else { return nil }
        do throws(CombiningProblem) {
            var changes: [(old: MapDocument.OwnedBrush, new: [MapDocument.Brush])] = []
            for old in brushes {
                changes.append((old, try old.brush.hollowed(thickness: thickness, dialect: document.dialect)))
            }
            replace(changes, named: "Hollow")
            return nil
        } catch {
            return refuse(.shapes(error))
        }
    }

    /// Joins the selected brushes into one, in one undo step.
    ///
    /// When together they aren't one proper brush, nothing changes, and ``refusal`` says why.
    public func merge() {
        combine("Merge") { brushes, dialect throws(CombiningProblem) in
            try MapDocument.Brush.merged(brushes, dialect: dialect)
        }
    }

    /// Keeps only what the selected brushes share, in one undo step.
    ///
    /// When they share nothing, nothing changes, and ``refusal`` says why.
    public func intersect() {
        combine("Intersect") { brushes, dialect throws(CombiningProblem) in
            try MapDocument.Brush.shared(by: brushes, dialect: dialect)
        }
    }

    /// Cuts the selected brushes out of everything they touch, in one undo step.
    ///
    /// They stay where they are. Only brushes that can be seen and aren't locked are cut: those of the level itself, and
    /// those of an entity that a selected brush belongs to. Curves are left whole, and so are brushes whose textures ask
    /// for it.
    ///
    /// - Parameter spared: Other brushes to leave alone, such as those that a view doesn't show.
    public func subtract(sparing spared: Set<MapDocument.ObjectID> = []) {
        cancel()
        let document = session.document
        let cutters = document.brushes(of: session.selection)
        guard !cutters.isEmpty else { return }
        let owners = Set(cutters.map(\.owner))
        let whole = session.hiddenObjects.union(document.untouchableObjects).union(spared).union(
            cutters.map(\.brush.id))
        let targets = document.ownedBrushes.filter { target in
            (target.isLoose || owners.contains(target.owner)) && !whole.contains(target.brush.id)
                && !target.brush.faces.allSatisfy { textureFacts($0.texture).forbidsCarving }
        }
        let changes = document.subtracting(cutters.map(\.brush), from: targets)
        if changes.isEmpty { refuse(.nothingToCut) } else { replace(changes, named: "Subtract") }
    }

    // MARK: Helpers

    /// Makes one brush of those that are selected.
    ///
    /// - Parameters:
    ///   - name: The change's name.
    ///   - make: Makes it. It gets the brushes and how the map's game reads the numbers.
    private func combine(
        _ name: String, _ make: ([MapDocument.Brush], MapDialect) throws(CombiningProblem) -> MapDocument.Brush
    ) {
        cancel()
        let document = session.document
        let brushes = document.brushes(of: session.selection)
        guard let first = brushes.first, brushes.count > 1 else { return }
        guard brushes.allSatisfy({ $0.owner == first.owner || $0.isLoose && first.isLoose }) else {
            refuse(.differentEntities)
            return
        }
        do throws(CombiningProblem) {
            let made = withOneContents(try make(brushes.map(\.brush), document.dialect), like: first.brush)
            replace([(first, [made])] + brushes.dropFirst().map { ($0, []) }, named: name)
        } catch {
            refuse(.shapes(error))
        }
    }

    /// Gives every face of a brush the same contents, as the compilers expect.
    ///
    /// - Parameters:
    ///   - brush: The brush, whose faces come from several others.
    ///   - model: The brush whose contents it gets, such as detail.
    /// - Returns: The brush.
    private func withOneContents(_ brush: MapDocument.Brush, like model: MapDocument.Brush) -> MapDocument.Brush {
        let hasFaceFlags = session.profile.features.contains(.faceFlags)
        let flags = { [textureFacts] (face: MapDocument.Face) in
            face.flags
                ?? (hasFaceFlags
                    ? textureFacts(face.texture).flags : MapSurfaceFlags(contents: 0, surfaceFlags: 0, value: 0))
        }
        guard let wanted = model.faces.first.map({ flags($0).contents }) else { return brush }
        var brush = brush
        for index in brush.faces.indices {
            var own = flags(brush.faces[index])
            guard own.contents != wanted else { continue }
            own.contents = wanted
            brush.faces[index].flags = own
        }
        return brush
    }

    /// Puts other brushes in the place of some, in one undo step.
    ///
    /// - Parameters:
    ///   - changes: The old brushes, each with those that take its place.
    ///   - name: The change's name.
    private func replace(
        _ changes: [(old: MapDocument.OwnedBrush, new: [MapDocument.Brush])], named name: String
    ) {
        session.beginPreview()
        session.preview { document, selection throws(MapEditError) in
            try document.replace(changes, selection: &selection)
            return true
        }
        session.endPreview(name)
    }

    /// Notes why a command did nothing.
    ///
    /// - Parameter reason: The reason.
    /// - Returns: The reason.
    @discardableResult
    func refuse(_ reason: Refusal) -> Refusal {
        refused = (reason, session.version, session.selection)
        return reason
    }
}
