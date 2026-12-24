// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SelectVertexByRay and SelectEdgeByRay, id's q3radiant/VERTSEL.CPP; MoveSelection, id's q3radiant/Drag.cpp
import RadiantGeometry
import RadiantMap

extension EditorTools {
    // MARK: Handles

    /// The handles on the corners or edges of the selected brushes and the points of the selected curves, while their tool is
    /// in use.
    public var cornerHandles: [CornerHandle] {
        if isDragging, case .corners(let corners)? = drag { return corners.movedHandles }
        return selectedCorners?.handles ?? []
    }

    /// The lines between the points of the selected curves, while the Vertices tool is in use.
    public var patchNets: [[MapPoint]] {
        if isDragging, case .corners(let corners)? = drag { return corners.nets }
        return selectedCorners?.nets() ?? []
    }

    /// The handles that move with the next drag.
    ///
    /// They are let go when something else is selected, or another tool is chosen.
    public var chosenHandles: Set<CornerHandle> {
        get {
            if isDragging, case .corners(let corners)? = drag {
                return Set(corners.chosen.map { $0.moved(by: corners.reached) })
            }
            guard let chosenCorners, chosenCorners.selection == session.selection else { return [] }
            return selectedCorners?.matching(chosenCorners.handles) ?? []
        }
        set { chosenCorners = newValue.isEmpty ? nil : (newValue, session.selection) }
    }

    /// The corners of the selected brushes, or `nil` with another tool or without a selection.
    private var selectedCorners: SelectedCorners? {
        guard tool == .vertices || tool == .edges, !session.selection.isEmpty else { return nil }
        let key = CornerKey(version: session.version, selection: session.selection, isEdges: tool == .edges)
        if let knownCorners, knownCorners.key == key { return knownCorners.corners }
        let document = session.document
        let corners = SelectedCorners(
            of: document.brushes(of: session.selection).map(\.brush),
            and: document.patches(of: session.selection).map(\.patch), dialect: document.dialect,
            isEdges: tool == .edges)
        knownCorners = (key, corners)
        return corners
    }

    // MARK: Moving

    /// Begins to move the chosen corners or edges.
    ///
    /// - Parameters:
    ///   - handle: The handle that was grabbed, which moves whether it was chosen or not.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    public func beginCornerMove(_ handle: CornerHandle, at place: PointerPlace, grid: Int) {
        let chosen = chosenHandles.union([handle])
        cancel()
        guard let corners = selectedCorners else { return }
        begin(.corners(CornerDrag(handle, with: chosen, of: corners, at: place, grid: Double(grid))))
    }

    /// Goes on with a drag of corners.
    ///
    /// - Parameters:
    ///   - corners: The drag.
    ///   - place: The pointer.
    ///   - modifiers: The keys that are held.
    func follow(_ corners: CornerDrag, to place: PointerPlace, modifiers: DragModifiers) {
        var corners = corners
        let offset = corners.offset(to: place, modifiers: modifiers)
        let changes = corners.go(to: offset, dialect: session.document.dialect, locksTextures: locksTextures)
        drag = .corners(corners)
        guard let changes else { return }
        if corners.reached == .zero { session.resetPreview() } else { show(changes) }
    }

    /// Ends a drag of corners.
    ///
    /// - Parameter corners: The drag.
    func finish(_ corners: CornerDrag) {
        let chosen = chosenHandles
        drag = nil
        session.endPreview(corners.isEdges ? "Move Edges" : "Move Vertices")
        chosenHandles = chosen
    }

    /// Moves the chosen corners in one undo step, or not at all when a brush would break.
    ///
    /// - Parameter offset: How far.
    func moveChosenCorners(by offset: MapPoint) {
        let chosen = chosenHandles
        guard let handle = chosen.first, let corners = selectedCorners else { return }
        cancel()
        var move = CornerDrag(handle, with: chosen, of: corners, at: .flat(.top, .zero), grid: 1)
        session.beginPreview()
        if let changes = move.go(to: offset, dialect: session.document.dialect, locksTextures: locksTextures),
            move.reached == offset
        {
            show(changes)
            chosenHandles = Set(chosen.map { $0.moved(by: offset) })
        }
        session.endPreview(tool == .edges ? "Move Edges" : "Move Vertices")
    }

    /// Shows brushes and curves whose corners moved.
    ///
    /// - Parameter changes: The brushes and curves.
    private func show(_ changes: CornerDrag.Changes) {
        session.preview { document, _ throws(MapEditError) in
            try document.updatePrimitives(Set(changes.brushes.keys).union(changes.curves.keys)) { primitive in
                if let change = changes.brushes[primitive.id] { primitive = .brush(change.brush) }
                if let shape = changes.curves[primitive.id] { primitive.setShape(shape) }
            }
            return true
        }
        guard locksTextures else { return pointOut([]) }
        pointOut(
            changes.brushes.flatMap { id, change in
                change.slidingWalls.map {
                    SlidingWall(brush: id, face: $0, texture: change.brush.faces[$0].texture)
                }
            })
    }
}
