// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// One of the three flat views of a map.
public enum FlatAxis: Int, CaseIterable, Sendable {
    /// Looking west along x, with y to the right and z up.
    case side

    /// Looking north along y, with x to the right and z up.
    case front

    /// Looking down along z, with x to the right and y up.
    case top

    /// The map's axis that runs to the right.
    public var across: Int { self == .side ? 1 : 0 }

    /// The map's axis that runs up.
    public var up: Int { self == .top ? 1 : 2 }

    /// Returns a point's place in the view.
    ///
    /// - Parameter point: The point.
    /// - Returns: The place: to the right, and up.
    public func flatten(_ point: MapPoint) -> SIMD2<Double> { SIMD2(point[across], point[up]) }

    /// Returns how near to the viewer a box reaches, more for nearer.
    ///
    /// - Parameter box: The box.
    /// - Returns: The place of its nearest side on the axis the view looks along.
    func nearness(of box: MapBox) -> Double { self == .front ? -box.minimum.y : box.maximum[rawValue] }
}

extension MapShapes {
    /// Finds the objects under the pointer in a flat view, the likeliest first.
    ///
    /// An object whose line lies under the pointer comes before one that only surrounds it. Of those that surround it
    /// the smallest comes first, so that a room doesn't hide what is in it.
    ///
    /// - Parameters:
    ///   - place: The pointer's place in the view.
    ///   - axis: The view.
    ///   - reach: How far from a line the pointer may be, in the map's units.
    ///   - isPickable: Returns `true` for the objects to look at.
    /// - Returns: The objects.
    public func picks(
        at place: SIMD2<Double>, in axis: FlatAxis, reach: Double, where isPickable: (Shape) -> Bool = { _ in true }
    ) -> [Pick] {
        var found: [(pick: Pick, isLine: Bool, area: Double, nearness: Double)] = []
        for id in order {
            guard let shape = shapes[id], !shape.box.isEmpty else { continue }
            let (low, high) = (axis.flatten(shape.box.minimum), axis.flatten(shape.box.maximum))
            guard all(place .>= low - reach), all(place .<= high + reach), isPickable(shape) else { continue }
            let outline = shape.outline.flatPolygons(in: axis)
            let distance = outline.map { Self.distance(from: place, toEdgesOf: $0) }.min() ?? .infinity
            let isLine = distance <= reach
            guard isLine || outline.contains(where: { Self.contains(place, in: $0) }) else { continue }
            let size = high - low
            found.append(
                (
                    Pick(id: id, face: nil, distance: isLine ? distance : 0), isLine, size.x * size.y,
                    axis.nearness(of: shape.box)
                ))
        }
        return found.sorted { first, second in
            if first.isLine != second.isLine { return first.isLine }
            // Lines that lie on one another differ only by rounding.
            if abs(first.pick.distance - second.pick.distance) > 1e-6 {
                return first.pick.distance < second.pick.distance
            }
            return first.area != second.area ? first.area < second.area : first.nearness > second.nearness
        }.map(\.pick)
    }

    /// Finds the face of a brush whose line is under the pointer in a flat view.
    ///
    /// A wall seen from its edge comes first, as its line is all that shows of it. Without one it is the face that the
    /// view looks at.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - place: The pointer's place in the view.
    ///   - axis: The view.
    ///   - reach: How far from a line the pointer may be, in the map's units.
    /// - Returns: The face's position in the brush, or `nil` when none is there.
    public func face(
        of brush: MapDocument.ObjectID, at place: SIMD2<Double>, in axis: FlatAxis, reach: Double
    ) -> Int? {
        guard case .brush(let shape)? = shapes[brush]?.outline else { return nil }
        var found: (index: Int, rank: Int, distance: Double)?
        for face in shape.faces {
            let polygon = face.corners.map(axis.flatten)
            let distance = Self.distance(from: place, toEdgesOf: polygon)
            // The front view looks along y, the others against their axis.
            let toward = face.plane.normal[axis.rawValue] * (axis == .front ? -1 : 1)
            let isEdge = abs(toward) < 1e-3
            guard isEdge ? distance <= reach : toward > 0 && (distance <= reach || Self.contains(place, in: polygon))
            else { continue }
            let new = (index: face.index, rank: isEdge ? 0 : 1, distance: isEdge ? distance : 0)
            if let old = found, (old.rank, old.distance) <= (new.rank, new.distance) { continue }
            found = new
        }
        return found?.index
    }

    /// Returns how far a place is from a polygon's edges.
    ///
    /// - Parameters:
    ///   - place: The place.
    ///   - polygon: The corners.
    /// - Returns: The distance to the nearest edge.
    private static func distance(from place: SIMD2<Double>, toEdgesOf polygon: [SIMD2<Double>]) -> Double {
        var nearest = Double.infinity
        for (index, start) in polygon.enumerated() {
            let line = polygon[(index + 1) % polygon.count] - start
            let length = (line * line).sum()
            let part = length > 0 ? min(1, max(0, ((place - start) * line).sum() / length)) : 0
            let offset = start + line * part - place
            nearest = min(nearest, (offset * offset).sum())
        }
        return nearest.squareRoot()
    }

    /// Returns `true` if a place lies in a convex polygon; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - place: The place.
    ///   - polygon: The corners, in either direction.
    /// - Returns: `true` if it is inside. A polygon seen from its edge has no inside.
    private static func contains(_ place: SIMD2<Double>, in polygon: [SIMD2<Double>]) -> Bool {
        var (hasLeft, hasRight) = (false, false)
        for (index, start) in polygon.enumerated() {
            let line = polygon[(index + 1) % polygon.count] - start
            let offset = place - start
            let turn = line.x * offset.y - line.y * offset.x
            if turn > 1e-9 { hasLeft = true }
            if turn < -1e-9 { hasRight = true }
        }
        return hasLeft != hasRight
    }
}

extension MapShapes.Outline {
    /// Returns the polygons that a flat view draws the lines of.
    ///
    /// - Parameter axis: The view.
    /// - Returns: The polygons: a brush's faces, a patch's squares or an entity's rectangle.
    fileprivate func flatPolygons(in axis: FlatAxis) -> [[SIMD2<Double>]] {
        switch self {
        case .brush(let brush): return brush.faces.map { $0.corners.map(axis.flatten) }
        case .patch(let patch):
            let places = patch.vertices.map { axis.flatten($0.position) }
            let triangles = patch.triangles
            return stride(from: 0, to: triangles.count, by: 3).map { start in
                triangles[start..<(start + 3)].map { places[$0] }
            }
        case .entity(let look):
            let box = look.box
            let (low, high) = (axis.flatten(box.minimum), axis.flatten(box.maximum))
            return [[low, SIMD2(high.x, low.y), high, SIMD2(low.x, high.y)]]
        }
    }
}
