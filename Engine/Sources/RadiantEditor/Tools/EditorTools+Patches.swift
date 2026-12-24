// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Patch_BrushToMesh, Patch_GenericMesh, Patch_CapCurrent, Patch_Thicken, Patch_AdjustSelected and
// Patch_ToggleInverted, id's q3radiant/PMESH.CPP
import RadiantGames
public import RadiantGeometry
import RadiantMap

/// Commands that make curves of the selected brushes, and change the selected curves.
extension EditorTools {
    /// Whether a brush is selected that ``makePatches(_:along:points:)`` can make a curve of.
    ///
    /// - Complexity: O(*n*) for the map's *n* primitives.
    public var canMakePatches: Bool {
        session.profile.features.contains(.patches)
            && !session.settledDocument.brushes(of: session.settledSelection).isEmpty
    }

    /// Whether a curve is selected, which the other commands need.
    ///
    /// - Complexity: O(*n*) for the map's *n* primitives.
    public var canEditPatches: Bool { !session.settledDocument.patches(of: session.settledSelection).isEmpty }

    // MARK: Commands

    /// Makes a curve of each selected brush, which it fills and takes the place of, in one undo step.
    ///
    /// ```swift
    /// tools.makePatches(.halfCylinder, along: .y)
    /// ```
    ///
    /// - Parameters:
    ///   - form: The curve's form.
    ///   - view: The axis that the view looks along, or `nil` for the 3D view.
    ///   - points: The numbers of points: across, which only a sheet uses, and along the curve's length.
    public func makePatches(_ form: PatchForm, along view: MapAxis?, points: SIMD2<Int> = [3, 3]) {
        cancel()
        guard session.profile.features.contains(.patches) else { return }
        let document = session.document
        var made: [MapDocument.ObjectID: MapPatch] = [:]
        for old in document.brushes(of: session.selection) {
            let box = BrushShape(old.brush, dialect: document.dialect).box
            guard !box.isEmpty else { continue }
            let patch = form.patch(filling: box, along: view, points: points, like: old.brush.faces.first)
            made[old.brush.id] = laidNaturally(patch)
        }
        guard !made.isEmpty else { return }
        session.beginPreview()
        session.preview { document, _ throws(MapEditError) in
            try document.updatePrimitives(Set(made.keys)) { primitive in
                if let patch = made[primitive.id] { primitive = .patch(MapDocument.Patch(shape: patch)) }
            }
            return true
        }
        session.endPreview("New Patch")
    }

    /// Closes the round ends of the selected curves, in one undo step.
    ///
    /// The caps are selected too. A curve gets no cap where one is already.
    ///
    /// - Parameter part: What is filled.
    public func capPatches(_ part: PatchCap) {
        let old = Set(session.document.allPatches.map { Set($0.patch.shape.columns.joined().map(\.position)) })
        changePatches("Cap", orElse: .nothingToCap) { patch, _ in
            let caps = patch.caps(part).filter { !old.contains(Set($0.columns.joined().map(\.position))) }
            guard !caps.isEmpty else { return nil }
            return [patch]
                + caps.map { cap in
                    cap.laidFlat(pictureSize: textureFacts(cap.texture).size, scale: session.profile.textureScale)
                }
        }
    }

    /// Gives the selected curves a back, so that each becomes a wall, in one undo step.
    ///
    /// - Parameters:
    ///   - thickness: How thick the walls are, in the map's units.
    ///   - closesEdges: Whether the edges between front and back are closed.
    /// - Returns: Why it can't be done, or `nil` when it was. If one curve bends too much for it, none is changed.
    @discardableResult
    public func thickenPatches(by thickness: Double, closesEdges: Bool) -> Refusal? {
        cancel()
        do throws(CombiningProblem) {
            var made: [MapDocument.ObjectID: [MapPatch]] = [:]
            for old in session.document.patches(of: session.selection) {
                let parts = try old.patch.shape.thickened(by: thickness, closesEdges: closesEdges)
                made[old.patch.id] = [old.patch.shape, parts[0]] + parts.dropFirst().map(laidNaturally)
            }
            replacePatches(made, named: "Thicken")
            return nil
        } catch {
            return refuse(.shapes(error))
        }
    }

    /// Gives each selected curve two more columns or rows, which leave its shape as it is.
    ///
    /// - Parameter direction: What is added: beside a chosen point, or where the curve is longest.
    public func insertPoints(_ direction: PatchDirection) {
        changePatches(direction == .columns ? "Insert Columns" : "Insert Rows", orElse: .tooManyPoints) {
            patch, chosen in
            patch.inserting(direction, near: direction == .columns ? chosen?.x : chosen?.y).map { [$0] }
        }
    }

    /// Takes two columns or rows from each selected curve.
    ///
    /// - Parameter direction: What is taken away: beside a chosen point, or where that changes the shape least.
    public func removePoints(_ direction: PatchDirection) {
        changePatches(direction == .columns ? "Remove Columns" : "Remove Rows", orElse: .tooFewPoints) {
            patch, chosen in
            patch.removing(direction, near: direction == .columns ? chosen?.x : chosen?.y).map { [$0] }
        }
    }

    /// Turns the selected curves so that they are seen from their other side.
    public func turnPatchesInsideOut() {
        changePatches("Turn Inside Out", orElse: .nothingToCap) { patch, _ in [patch.turnedInsideOut()] }
    }

    // MARK: Helpers

    /// Returns a curve with its picture as large as the game shows it on walls.
    ///
    /// - Parameter patch: The curve.
    /// - Returns: The new curve.
    func laidNaturally(_ patch: MapPatch) -> MapPatch {
        patch.laidNaturally(pictureSize: textureFacts(patch.texture).size, scale: session.profile.textureScale)
    }

    /// Changes the selected curves in one undo step.
    ///
    /// - Parameters:
    ///   - name: The change's name.
    ///   - refusal: Why nothing is done, when no curve can be changed.
    ///   - change: Returns what takes a curve's place, or `nil` when it stays as it is. It gets the curve, and the
    ///     column and row of its first chosen point.
    private func changePatches(
        _ name: String, orElse refusal: Refusal, _ change: (MapPatch, SIMD2<Int>?) -> [MapPatch]?
    ) {
        let chosen = tool == .vertices ? chosenHandles.map(\.first) : []
        let handles = chosenHandles
        cancel()
        let patches = session.document.patches(of: session.selection).map(\.patch)
        guard !patches.isEmpty else { return }
        var made: [MapDocument.ObjectID: [MapPatch]] = [:]
        let proper = patches.filter(\.shape.hasProperSize)
        for patch in proper { made[patch.id] = change(patch.shape, patch.shape.place(ofFirst: chosen)) }
        guard !made.isEmpty else {
            refuse(proper.isEmpty ? .shapes(.brokenPatch) : refusal)
            return
        }
        replacePatches(made, named: name)
        if !handles.isEmpty { chosenHandles = handles }
    }

    /// Puts other curves in the place of some, in one undo step.
    ///
    /// - Parameters:
    ///   - made: What takes the place of each curve. The first gets its place in the file, and the others go to the same
    ///     entity and are selected.
    ///   - name: The change's name.
    private func replacePatches(_ made: [MapDocument.ObjectID: [MapPatch]], named name: String) {
        guard !made.isEmpty else { return }
        session.beginPreview()
        session.preview { document, selection throws(MapEditError) in
            let old = document.patches(of: selection)
            try document.updatePrimitives(Set(made.keys)) { primitive in
                if let shape = made[primitive.id]?.first { primitive.setShape(shape) }
            }
            for patch in old {
                guard let others = made[patch.patch.id]?.dropFirst(), !others.isEmpty else { continue }
                let primitives = others.map { MapDocument.Primitive.patch(MapDocument.Patch(shape: $0)) }
                selection.formUnion(try document.add(primitives, to: patch.owner))
            }
            return true
        }
        session.endPreview(name)
    }
}

extension MapDocument {
    /// A curve with the entity that has it.
    struct OwnedPatch {
        /// The curve.
        let patch: Patch

        /// The entity.
        let owner: ObjectID
    }

    /// Every curve of the map, in its order.
    ///
    /// - Complexity: O(*n*) for the map's *n* primitives.
    var allPatches: [OwnedPatch] {
        entities.flatMap { entity in
            entity.primitives.compactMap { primitive -> OwnedPatch? in
                guard case .patch(let patch) = primitive else { return nil }
                return OwnedPatch(patch: patch, owner: entity.id)
            }
        }
    }

    /// Returns the curves that some selected objects stand for.
    ///
    /// - Parameter selection: The objects.
    /// - Returns: The curves in the map's order.
    func patches(of selection: Set<ObjectID>) -> [OwnedPatch] {
        guard !selection.isEmpty else { return [] }
        let chosen = bodies(of: selection).primitives
        return allPatches.filter { chosen.contains($0.patch.id) }
    }
}

extension MapPatch {
    /// Finds the first of the curve's points that is at one of some places.
    ///
    /// - Parameter places: The places.
    /// - Returns: Its column and row, or `nil` when none is.
    fileprivate func place(ofFirst places: [MapPoint]) -> SIMD2<Int>? {
        guard !places.isEmpty else { return nil }
        for (column, points) in columns.enumerated() {
            for (row, point) in points.enumerated() {
                let isThere = places.contains { place in
                    let gap = place - point.position
                    return max(abs(gap.x), abs(gap.y), abs(gap.z)) <= PlaceIndex.reach
                }
                if isThere { return [column, row] }
            }
        }
        return nil
    }
}

extension MapDocument.Primitive {
    /// Gives a curve another shape.
    ///
    /// It keeps its comments, and the words that only another editor knows.
    ///
    /// - Parameter shape: The shape. A brush stays as it is.
    mutating func setShape(_ shape: MapPatch) {
        guard case .patch(var patch) = self else { return }
        patch.shape = shape
        self = .patch(patch)
    }
}
