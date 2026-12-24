// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: MoveSelection's part for vertices and edges, id's q3radiant/Drag.cpp
import RadiantFoundation
import RadiantGeometry
import RadiantMap
import simd

/// A drag of corners or edges, worked out each time from where it began.
struct CornerDrag {
    /// How often the way to a place that can't be reached is halved, to find how far the drag gets.
    private static let halvings = 6

    /// What becomes of the brushes and curves.
    struct Changes {
        /// The brushes, by their identifiers.
        var brushes: [MapDocument.ObjectID: CornerChange] = [:]

        /// The curves, by theirs.
        var curves: [MapDocument.ObjectID: MapPatch] = [:]
    }

    /// The drag as if the handle were an object.
    private var move: MoveDrag

    /// The brushes that change, with the positions of the corners that move.
    private let parts: [(part: SelectedCorners.Part, moved: Set<Int>)]

    /// The curves that change.
    private let curves: [SelectedCorners.Curve]

    /// The places that move, by their positions among all.
    private let moving: Set<Int>

    /// Everything that can be taken hold of, as it was when the drag began.
    private let corners: SelectedCorners

    /// The handles that move.
    let chosen: Set<CornerHandle>

    /// The corner that goes to the grid.
    private let corner: MapPoint

    /// The grid's step.
    private let grid: Double

    /// Whether edges are dragged.
    let isEdges: Bool

    /// How far the corners have come.
    private(set) var reached = MapPoint.zero

    /// Begins a drag.
    ///
    /// - Parameters:
    ///   - handle: The handle that was grabbed.
    ///   - chosen: The handles that move.
    ///   - corners: The corners of what is selected.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    init(
        _ handle: CornerHandle, with chosen: Set<CornerHandle>, of corners: SelectedCorners, at place: PointerPlace,
        grid: Double
    ) {
        move = MoveDrag(at: place, grabbed: handle.place, grid: grid, originals: nil)
        let moving = Set(chosen.flatMap(\.points).compactMap(corners.places.position))
        parts = corners.parts.compactMap { part in
            let moved = Set(part.places.indices.filter { moving.contains(part.places[$0]) })
            return moved.isEmpty ? nil : (part, moved)
        }
        curves = corners.curves.filter { $0.places.contains { $0.contains(where: moving.contains) } }
        self.moving = moving
        // A handle beside a chosen one moves with it when both its ends do.
        self.chosen = Set(
            corners.handles.filter {
                $0.points.allSatisfy { corners.places.position(of: $0).map(moving.contains) == true }
            })
        self.corners = corners
        corner = handle.first
        self.grid = grid
        isEdges = handle.second != nil
    }

    /// The handles as the drag has moved them.
    var movedHandles: [CornerHandle] { corners.handles.map { chosen.contains($0) ? $0.moved(by: reached) : $0 } }

    /// The lines between the points of curves as the drag has moved them.
    var nets: [[MapPoint]] { corners.nets(moving: moving, by: reached) }

    /// Follows the pointer.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - modifiers: The keys that are held.
    /// - Returns: How far the corners should go. The one that was grabbed goes to the grid along the axes it moves on.
    mutating func offset(to place: PointerPlace, modifiers: DragModifiers) -> MapPoint {
        aligned(move.way(to: place, modifiers: modifiers))
    }

    /// Returns a move that ends on the grid.
    ///
    /// - Parameter way: The move.
    /// - Returns: The nearest move that brings the grabbed corner to the grid. Along an axis where it is less than half
    ///   a step, the corner stays, on the grid or off it.
    private func aligned(_ way: MapPoint) -> MapPoint {
        let goal = ((corner + way) / grid).rounded(.toNearestOrAwayFromZero) * grid
        return (goal - corner).replacing(with: 0, where: abs(way) .< MapPoint(repeating: grid / 2))
    }

    /// Works out the brushes for a move, or for as much of it as can be made.
    ///
    /// - Parameters:
    ///   - offset: How far the corners should go.
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: Whether textures turn with their walls.
    /// - Returns: The brushes and curves, or `nil` when the corners stay where the drag has brought them.
    mutating func go(
        to offset: MapPoint, dialect: MapDialect, locksTextures: Bool
    ) -> Changes? {
        guard offset != reached else { return nil }
        let start = reached
        if let changes = changes(by: offset, dialect: dialect, locksTextures: locksTextures) {
            reached = offset
            return changes
        }
        var best: Changes?
        var (low, high) = (0.0, 1.0)
        for _ in 0..<Self.halvings {
            let part = (low + high) / 2
            let place = aligned(start + (offset - start) * part)
            guard place != reached else {
                low = part
                continue
            }
            if let changes = changes(by: place, dialect: dialect, locksTextures: locksTextures) {
                (best, reached, low) = (changes, place, part)
            } else {
                high = part
            }
        }
        return best
    }

    /// Works out the brushes for a move.
    ///
    /// - Parameters:
    ///   - offset: How far the corners go.
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: Whether textures turn with their walls.
    /// - Returns: The brushes and curves, or `nil` when a brush would break.
    private func changes(
        by offset: MapPoint, dialect: MapDialect, locksTextures: Bool
    ) -> Changes? {
        var result = Changes()
        for (part, moved) in parts {
            guard
                let change = part.brush.movingCorners(
                    moved, of: part.corners, by: offset, dialect: dialect, locksTextures: locksTextures)
            else { return nil }
            result.brushes[part.brush.id] = change
        }
        for curve in curves {
            var shape = curve.patch.shape
            for (column, places) in curve.places.enumerated() {
                for (row, place) in places.enumerated() where moving.contains(place) {
                    shape.columns[column][row].position += offset
                }
            }
            result.curves[curve.patch.id] = shape
        }
        return result
    }
}
