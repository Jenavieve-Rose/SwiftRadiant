// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// A line from the viewer through the pointer.
public struct PickRay: Equatable, Sendable {
    /// Where the line starts.
    public var origin: MapPoint

    /// The direction it runs in, one unit long.
    public var direction: SIMD3<Double>

    /// Creates a line, or returns `nil` when it has no direction.
    ///
    /// - Parameters:
    ///   - origin: Where it starts.
    ///   - direction: The direction, of any length.
    public init?(origin: MapPoint, direction: SIMD3<Double>) {
        guard let unit = direction.unit else { return nil }
        self.origin = origin
        self.direction = unit
    }

    /// Returns the part of the line inside a box, or `nil` when it misses.
    ///
    /// - Parameter box: The box.
    /// - Returns: The distances at which it enters and leaves. The first is negative when it starts inside.
    func crossing(_ box: MapBox) -> (enter: Double, leave: Double)? {
        var (enter, leave) = (-Double.infinity, Double.infinity)
        for axis in 0..<3 {
            guard direction[axis] != 0 else {
                if origin[axis] < box.minimum[axis] || origin[axis] > box.maximum[axis] { return nil }
                continue
            }
            let first = (box.minimum[axis] - origin[axis]) / direction[axis]
            let second = (box.maximum[axis] - origin[axis]) / direction[axis]
            enter = max(enter, min(first, second))
            leave = min(leave, max(first, second))
        }
        return enter <= leave && leave >= 0 ? (enter, leave) : nil
    }

    /// Returns how far away the line hits a triangle from either side, or `nil` when it misses.
    ///
    /// - Parameters:
    ///   - first: A corner.
    ///   - second: The next corner.
    ///   - third: The last corner.
    /// - Returns: The distance.
    func distance(toTriangle first: MapPoint, _ second: MapPoint, _ third: MapPoint) -> Double? {
        let (along, up) = (second - first, third - first)
        let cross = direction.cross(up)
        let volume = along.dot(cross)
        guard abs(volume) > 1e-12 else { return nil }
        let offset = origin - first
        let u = offset.dot(cross) / volume
        let turned = offset.cross(along)
        let v = direction.dot(turned) / volume
        let distance = up.dot(turned) / volume
        return u >= 0 && v >= 0 && u + v <= 1 && distance >= 0 ? distance : nil
    }
}

/// An object under the pointer.
public struct Pick: Equatable, Sendable {
    /// The object.
    public let id: MapDocument.ObjectID

    /// The position of the brush's face that was hit, or `nil` for another kind of object or in a flat view.
    public let face: Int?

    /// The distance from the viewer.
    ///
    /// In a flat view it is the distance from the pointer to the nearest line, or 0.
    public let distance: Double
}

extension MapShapes {
    /// Finds the objects along a line, the nearest first.
    ///
    /// Brushes and boxes count only from outside: a viewer inside one doesn't see it. Patches count from both sides.
    ///
    /// - Parameters:
    ///   - ray: The line.
    ///   - isPickable: Returns `true` for the objects to look at, which leaves out hidden and locked ones.
    /// - Returns: The objects.
    public func picks(along ray: PickRay, where isPickable: (Shape) -> Bool = { _ in true }) -> [Pick] {
        var picks: [Pick] = []
        for id in order {
            guard let shape = shapes[id], !shape.box.isEmpty, let crossing = ray.crossing(shape.box) else { continue }
            guard isPickable(shape) else { continue }
            switch shape.outline {
            case .brush(let brush):
                guard let (face, distance) = brush.hit(by: ray) else { continue }
                picks.append(Pick(id: id, face: face, distance: distance))
            case .patch(let patch):
                guard let distance = patch.hit(by: ray) else { continue }
                picks.append(Pick(id: id, face: nil, distance: distance))
            case .entity:
                guard crossing.enter >= 0 else { continue }
                picks.append(Pick(id: id, face: nil, distance: crossing.enter))
            }
        }
        // The sort is stable, so of two at one distance the first in the map wins.
        return picks.sorted { $0.distance < $1.distance }
    }
}

extension BrushShape {
    /// Returns the face a line enters the brush through, or `nil` when it misses or starts inside.
    ///
    /// - Parameter ray: The line.
    /// - Returns: The face's position in the map's brush, and the distance to it.
    func hit(by ray: PickRay) -> (face: Int, distance: Double)? {
        var (enter, leave) = (-Double.infinity, Double.infinity)
        var entered: Int?
        for face in faces {
            let slope = face.plane.normal.dot(ray.direction)
            let height = face.plane.height(of: ray.origin)
            guard slope != 0 else {
                if height > 0 { return nil }
                continue
            }
            let distance = -height / slope
            if slope > 0 {
                leave = min(leave, distance)
            } else if distance > enter {
                enter = distance
                entered = face.index
            }
        }
        guard let entered, enter >= 0, enter <= leave else { return nil }
        return (entered, enter)
    }
}

extension PatchShape {
    /// Returns the distance at which a line first hits the surface, or `nil` when it misses.
    ///
    /// - Parameter ray: The line.
    /// - Returns: The distance.
    func hit(by ray: PickRay) -> Double? {
        var nearest: Double?
        for row in 0..<max(0, height - 1) {
            for column in 0..<max(0, width - 1) {
                let corner = row * width + column
                let ends = (vertices[corner + 1].position, vertices[corner + width].position)
                let triangles = [vertices[corner].position, vertices[corner + width + 1].position]
                for other in triangles {
                    guard let distance = ray.distance(toTriangle: other, ends.0, ends.1) else { continue }
                    nearest = min(nearest ?? .infinity, distance)
                }
            }
        }
        return nearest
    }
}
