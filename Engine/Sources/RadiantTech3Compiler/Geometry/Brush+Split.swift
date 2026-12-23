// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: WindingIsTiny, WindingIsHuge, BrushMostlyOnSide and SplitBrush, id's q3map/brush.c

extension Winding {
    /// Whether vertex snapping would crush the polygon (`WindingIsTiny`).
    ///
    /// It is tiny unless at least three of its edges are longer than 0.2 units (`EDGE_LENGTH`).
    var isTiny: Bool {
        var edges = 0
        for index in points.indices {
            let next = points[(index + 1) % points.count]
            guard GeometryMath.length(next - points[index]) > 0.2 else { continue }
            edges += 1
            if edges == 3 { return false }
        }
        return true
    }

    /// Whether some point lies outside the world (`WindingIsHuge`).
    var isHuge: Bool {
        points.contains { point in
            (0..<3).contains {
                point[$0] <= GeometryConstants.minimumWorldCoordinate
                    || point[$0] >= GeometryConstants.maximumWorldCoordinate
            }
        }
    }
}

extension Brush {
    /// The side of a plane the brush reaches furthest past (`BrushMostlyOnSide`).
    ///
    /// - Parameter plane: The plane.
    /// - Returns: True for the front.
    func isMostlyInFront(of plane: GeometryPlane) -> Bool {
        var furthest: Float = 0
        var isFront = true
        for winding in sides.compactMap(\.winding) {
            for point in winding.points {
                let distance = GeometryMath.dot(point, plane.normal) - plane.distance
                if distance > furthest {
                    furthest = distance
                    isFront = true
                }
                if -distance > furthest {
                    furthest = -distance
                    isFront = false
                }
            }
        }
        return isFront
    }

    /// The brush's parts in front of and behind a plane (`SplitBrush`).
    ///
    /// - Parameters:
    ///   - planeNumber: The plane's number.
    ///   - planes: The map's planes.
    /// - Returns: The parts; either may be nil.
    func split(by planeNumber: Int, planes: PlaneSet) -> (front: Brush?, back: Brush?) {
        let plane = planes[planeNumber]
        let (frontmost, backmost) = reach(past: plane)
        if frontmost < 0.1 { return (nil, self) }
        if backmost > -0.1 { return (self, nil) }
        guard let middle = middleWinding(plane: plane, planes: planes), !middle.isTiny else {
            return isMostlyInFront(of: plane) ? (self, nil) : (nil, self)
        }
        var parts = clippedSides(by: plane)
        let isValid = parts.indices.map { index in
            parts[index].bound()
            return parts[index].sides.count >= 3 && parts[index].isInsideWorld
        }
        guard isValid[0] && isValid[1] else {
            return (isValid[0] ? self : nil, isValid[1] ? self : nil)
        }
        for index in 0..<2 {
            var side = BrushSide(plane: planeNumber ^ index ^ 1, shader: nil)
            side.winding = middle
            parts[index].sides.append(side)
        }
        let kept = parts.map { $0.volume(planes: planes) < 1 ? nil : $0 }
        return (kept[0], kept[1])
    }

    /// How far the brush's points reach in front of and behind a plane.
    ///
    /// - Parameter plane: The plane.
    /// - Returns: The largest distance in front, and the most negative distance behind; 0 for a side with none.
    private func reach(past plane: GeometryPlane) -> (front: Float, back: Float) {
        var frontmost: Float = 0
        var backmost: Float = 0
        for winding in sides.compactMap(\.winding) {
            for point in winding.points {
                let distance = GeometryMath.dot(point, plane.normal) - plane.distance
                if distance > 0 && distance > frontmost { frontmost = distance }
                if distance < 0 && distance < backmost { backmost = distance }
            }
        }
        return (frontmost, backmost)
    }

    /// Two copies of the brush, each with the pieces of its sides on one side of a plane.
    ///
    /// - Parameter plane: The plane.
    /// - Returns: The front copy, then the back one, neither closed nor bounded yet.
    private func clippedSides(by plane: GeometryPlane) -> [Brush] {
        var parts = [self, self]
        for index in 0..<2 { parts[index].sides = [] }
        for side in sides {
            guard let winding = side.winding else { continue }
            let cut = winding.clip(normal: plane.normal, distance: plane.distance, epsilon: 0)
            for (index, piece) in [cut.front, cut.back].enumerated() {
                guard let piece else { continue }
                var copy = side
                copy.winding = piece
                parts[index].sides.append(copy)
            }
        }
        return parts
    }

    /// Whether the bounds lie inside the world's limits (the check after `BoundBrush` in `SplitBrush`).
    private var isInsideWorld: Bool {
        (0..<3).allSatisfy {
            bounds.mins[$0] >= GeometryConstants.minimumWorldCoordinate
                && bounds.maxs[$0] <= GeometryConstants.maximumWorldCoordinate
        }
    }

    /// The splitting plane's polygon cut by every side but the back sides.
    ///
    /// - Parameters:
    ///   - plane: The splitting plane.
    ///   - planes: The map's planes.
    /// - Returns: The polygon, or nil when cut away.
    private func middleWinding(plane: GeometryPlane, planes: PlaneSet) -> Winding? {
        var winding: Winding? = Winding(plane: plane.normal, distance: plane.distance)
        for side in sides where !side.isBackSide {
            guard let current = winding else { break }
            let cut = planes[side.plane ^ 1]
            winding = current.chopped(normal: cut.normal, distance: cut.distance, epsilon: 0)
        }
        return winding
    }
}
