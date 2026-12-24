// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Drag_Begin and MoveSelection, id's q3radiant/Drag.cpp; Brush_Create, id's q3radiant/Brush.cpp
import RadiantGeometry
import RadiantMap

/// What a drag that is under way changes, worked out each time from where it began.
struct MoveDrag {
    /// Where the pointer's place counts from.
    ///
    /// It starts anew when the drag changes between along and up.
    private var anchor: MapPoint

    /// How far the drag had come at ``anchor``.
    private var settled = MapPoint.zero

    /// How far the drag has come, before it is put on the grid.
    private var distance = MapPoint.zero

    /// Whether the drag goes up and down.
    private var isVertical = false

    /// What it moves copies of, or `nil` when it moves the objects themselves.
    let originals: Set<MapDocument.ObjectID>?

    /// The grid's step.
    let grid: Double

    /// Begins a drag.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - point: The point of the object that was grabbed.
    ///   - grid: The grid's step.
    ///   - originals: What it moves copies of, or `nil` when it moves the objects themselves.
    init(at place: PointerPlace, grabbed point: MapPoint, grid: Double, originals: Set<MapDocument.ObjectID>?) {
        self.grid = grid
        self.originals = originals
        anchor = point
        if case .flat(let view, let place) = place {
            anchor[view.across] = place.x
            anchor[view.up] = place.y
        }
    }

    /// Follows the pointer.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - modifiers: The keys that are held.
    /// - Returns: How far the objects move, in whole steps of the grid.
    mutating func offset(to place: PointerPlace, modifiers: DragModifiers) -> MapPoint {
        (way(to: place, modifiers: modifiers) / grid).rounded(.toNearestOrAwayFromZero) * grid
    }

    /// Follows the pointer without the grid.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - modifiers: The keys that are held.
    /// - Returns: How far the pointer has come.
    mutating func way(to place: PointerPlace, modifiers: DragModifiers) -> MapPoint {
        switch place {
        case .flat(let view, let place):
            distance[view.across] = place.x - anchor[view.across]
            distance[view.up] = place.y - anchor[view.up]
        case .solid:
            if modifiers.contains(.vertical) != isVertical {
                isVertical.toggle()
                anchor += distance - settled
                settled = distance
                // The pointer rarely lies on the new plane at the old point, so what it is over now counts as there.
                if let start = point(at: place) { anchor = start }
            }
            guard let point = point(at: place) else { break }
            distance = settled + (isVertical ? [0, 0, point.z - anchor.z] : point - anchor)
        }
        var offset = distance
        if modifiers.contains(.straight), !isVertical {
            let largest = (0..<3).max { abs(offset[$0]) < abs(offset[$1]) } ?? 0
            for axis in 0..<3 where axis != largest { offset[axis] = 0 }
        }
        return offset
    }

    /// Returns the pointer's place on the plane the drag runs along.
    ///
    /// - Parameter place: The pointer.
    /// - Returns: The point, or `nil` when it isn't over the plane.
    private func point(at place: PointerPlace) -> MapPoint? {
        isVertical ? place.uprightPoint(through: anchor) : place.point(across: .z, at: anchor.z)
    }
}

/// A drag of one side of the selection's box.
struct ResizeDrag {
    /// The axis the side moves along.
    let axis: MapAxis

    /// Whether it is the side with the larger coordinate.
    let isHigh: Bool

    /// The box before.
    let box: MapBox

    /// The grid's step.
    let grid: Double

    /// Where the pointer was along the axis when the drag began.
    private let start: Double

    /// Begins a drag, or returns `nil` in a view that looks along the axis.
    ///
    /// - Parameters:
    ///   - axis: The axis.
    ///   - isHigh: Whether it is the side with the larger coordinate.
    ///   - box: The selection's box.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    init?(_ axis: MapAxis, isHigh: Bool, of box: MapBox, at place: PointerPlace, grid: Double) {
        self.axis = axis
        self.isHigh = isHigh
        self.box = box
        self.grid = grid
        guard let start = place.level(along: axis, through: box.center) else { return nil }
        self.start = start
    }

    /// The side's place before.
    var side: Double { isHigh ? box.maximum[axis.rawValue] : box.minimum[axis.rawValue] }

    /// Follows the pointer.
    ///
    /// - Parameter place: The pointer.
    /// - Returns: The side's new place: on the grid, and at least one step from the other side unless the box was
    ///   thinner. It is `nil` when the pointer says nothing.
    func side(at place: PointerPlace) -> Double? {
        guard let level = place.level(along: axis, through: box.center) else { return nil }
        let wanted = ((side + level - start) / grid).rounded(.toNearestOrAwayFromZero) * grid
        let least = min(grid, box.size[axis.rawValue])
        return isHigh
            ? max(wanted, box.minimum[axis.rawValue] + least) : min(wanted, box.maximum[axis.rawValue] - least)
    }

    /// Returns a brush with its walls on the side moved.
    ///
    /// - Parameters:
    ///   - brush: The brush before.
    ///   - side: The side's new place.
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: Whether textures stay in place.
    /// - Returns: The new brush, which is the old one when it has nothing on the side, or `nil` when it can't be made.
    func resized(
        _ brush: MapDocument.Brush, to side: Double, dialect: MapDialect, locksTextures: Bool
    ) -> MapDocument.Brush? {
        let shape = BrushShape(brush, dialect: dialect)
        let isAtSide = { (point: MapPoint) in abs(point[axis.rawValue] - self.side) < 0.1 }
        let touching = shape.faces.filter { $0.corners.contains(where: isAtSide) }
        guard !touching.isEmpty else { return brush }
        var walls = touching.filter { $0.corners.allSatisfy(isAtSide) }
        if walls.isEmpty {
            // Nothing lies flat on the side, so the wall that faces it most moves.
            let sign = isHigh ? 1.0 : -1.0
            let steepest = touching.max {
                $0.plane.normal[axis.rawValue] * sign < $1.plane.normal[axis.rawValue] * sign
            }
            walls = [steepest].compactMap(\.self)
        }
        var offset = MapPoint.zero
        offset[axis.rawValue] = side - self.side
        return brush.movingFaces(
            Set(walls.map(\.index)), by: offset, dialect: dialect, locksTextures: locksTextures)
    }

    /// Returns a patch stretched to the side's new place.
    ///
    /// - Parameters:
    ///   - patch: The patch before.
    ///   - side: The side's new place.
    /// - Returns: The new patch, which is the old one when it doesn't reach the side.
    func resized(_ patch: MapDocument.Patch, to side: Double) -> MapDocument.Patch {
        let size = box.size[axis.rawValue]
        let points = patch.shape.columns.joined()
        guard size > 0, points.contains(where: { abs($0.position[axis.rawValue] - self.side) < 0.1 }) else {
            return patch
        }
        var factors = SIMD3<Double>.one
        factors[axis.rawValue] = abs(side - (isHigh ? box.minimum : box.maximum)[axis.rawValue]) / size
        return patch.transformed(by: .scale(by: factors, about: isHigh ? box.minimum : box.maximum))
    }
}

/// A drag of the wall of one face.
struct FaceDrag {
    /// The face.
    let face: MapFaceID

    /// The axis the wall moves along: the one it faces most, of those the view shows.
    private let axis: MapAxis

    /// The wall's middle.
    private let center: MapPoint

    /// The wall's place along ``axis``, or `nil` for a wall that leans and has no one place.
    private let side: Double?

    /// The grid's step.
    private let grid: Double

    /// Where the pointer was along the axis when the drag began.
    private let start: Double

    /// Begins a drag, or returns `nil` in a view that looks straight at the wall, or for a face that is no wall.
    ///
    /// - Parameters:
    ///   - face: The face.
    ///   - brush: Its brush.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    ///   - dialect: How the map's game reads the numbers.
    init?(_ face: MapFaceID, of brush: MapDocument.Brush, at place: PointerPlace, grid: Double, dialect: MapDialect) {
        let shape = BrushShape(brush, dialect: dialect)
        guard let wall = shape.faces.first(where: { $0.index == face.index }) else { return nil }
        let center = wall.corners.reduce(.zero, +) / Double(wall.corners.count)
        let normal = wall.plane.normal
        let axes = MapAxis.allCases.filter { axis in
            guard case .flat(let view, _) = place else { return true }
            return axis.rawValue == view.across || axis.rawValue == view.up
        }
        guard let axis = axes.max(by: { abs(normal[$0.rawValue]) < abs(normal[$1.rawValue]) }),
            abs(normal[axis.rawValue]) > 0.01, let start = place.level(along: axis, through: center)
        else { return nil }
        self.face = face
        self.axis = axis
        self.center = center
        self.start = start
        self.grid = grid
        side = abs(normal[axis.rawValue]) > 0.9999 ? center[axis.rawValue] : nil
    }

    /// Follows the pointer.
    ///
    /// - Parameter place: The pointer.
    /// - Returns: How far the wall moves, onto the grid, or `nil` when the pointer says nothing.
    func offset(at place: PointerPlace) -> MapPoint? {
        guard let level = place.level(along: axis, through: center) else { return nil }
        let before = side ?? 0
        var offset = MapPoint.zero
        let isMoved = abs(level - start) >= grid / 2
        // A wall that isn't on the grid goes there only once it is dragged.
        offset[axis.rawValue] =
            isMoved ? ((before + level - start) / grid).rounded(.toNearestOrAwayFromZero) * grid - before : 0
        return offset
    }
}
