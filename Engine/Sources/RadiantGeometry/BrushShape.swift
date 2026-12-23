// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseRawBrush, RemoveDuplicateBrushPlanes and CreateBrushWindings, id's q3map/map.c and brush.c;
// BaseWindingForPlane and ChopWindingInPlace, id's common/polylib.c
public import RadiantMap

/// A brush as a solid: the polygon of each face, and the box around them.
///
/// A map file has only the planes. This cuts each plane by the others, as the compilers do, in `Double`.
///
/// ```swift
/// let shape = BrushShape(brush, dialect: profile.map)
/// if let problem = shape.problem { report(problem) }
/// ```
public struct BrushShape: Equatable, Sendable {
    /// Why a brush encloses nothing, so that the compilers leave it out.
    public enum Problem: Equatable, Sendable {
        /// Two faces lie on one plane and look opposite ways.
        case facesOpposed(Int, Int)

        /// The faces enclose no space.
        case hasNoVolume

        /// The faces leave the brush open, so it would go on forever.
        case isOpen
    }

    /// A face's polygon.
    public struct Face: Equatable, Sendable {
        /// The face's position in the map's brush.
        public let index: Int

        /// The face's plane, looking out of the brush.
        public let plane: FacePlane

        /// The polygon's corners, counterclockwise when seen from outside.
        public let corners: [MapPoint]

        /// Where the texture lies.
        public let placement: TexturePlacement
    }

    /// The farthest from the middle that a brush's corner can be, twice as far as any of the games allows.
    static let farthest = 131_072.0

    /// The faces that have a polygon, in the brush's order.
    ///
    /// It is empty when the brush has a ``problem``.
    public let faces: [Face]

    /// The faces that add nothing: their points lie on one line, they repeat another, or the others cut them off.
    public let unusedFaces: [Int]

    /// The box around the brush.
    public let box: MapBox

    /// What is wrong with the brush, or `nil`.
    public let problem: Problem?

    /// Works out a brush's shape.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - dialect: How the map's game reads the numbers of a face.
    public init(_ brush: MapDocument.Brush, dialect: MapDialect) {
        self.init(BrushWall.walls(of: brush), dialect: dialect)
    }

    /// Works out the shape that some walls enclose.
    ///
    /// - Parameters:
    ///   - walls: The walls.
    ///   - dialect: How the map's game reads the numbers.
    init(_ walls: [BrushWall], dialect: MapDialect) {
        var planes: [(index: Int, plane: FacePlane)] = []
        var opposed: Problem?
        for (index, wall) in walls.enumerated() {
            guard let plane = FacePlane(wall.points, snaps: dialect.snapsPlanes),
                !planes.contains(where: { $0.plane.isSame(as: plane) })
            else {
                continue
            }
            if let other = planes.first(where: { $0.plane.isSame(as: plane.reversed) }) {
                opposed = opposed ?? .facesOpposed(other.index, index)
            }
            planes.append((index, plane))
        }
        var faces: [Face] = []
        var box = MapBox.empty
        if opposed == nil {
            for (index, plane) in planes {
                let corners = Self.polygon(on: plane, cutBy: planes.lazy.filter { $0.index != index }.map(\.plane))
                guard corners.count >= 3 else { continue }
                for corner in corners { box.insert(corner) }
                let placement = TexturePlacement(walls[index].projection, on: plane, dialect: dialect)
                faces.append(Face(index: index, plane: plane, corners: corners, placement: placement))
            }
        }
        let problem = opposed ?? Self.problem(box)
        self.problem = problem
        self.faces = problem == nil ? faces : []
        self.box = problem == nil ? box : .empty
        let used = Set(faces.map(\.index))
        unusedFaces = walls.indices.filter { !used.contains($0) }
    }

    /// Returns what is wrong with a brush whose corners fill a box (`BoundBrush`).
    ///
    /// - Parameter box: The box.
    /// - Returns: The problem, or `nil`.
    private static func problem(_ box: MapBox) -> Problem? {
        guard !box.isEmpty, all(box.size .> Double(Float.ulpOfOne)) else { return .hasNoVolume }
        let isInside = all(box.minimum .> -farthest) && all(box.maximum .< farthest)
        return isInside ? nil : .isOpen
    }

    /// Cuts a plane by others to the polygon behind all of them.
    ///
    /// - Parameters:
    ///   - plane: The plane.
    ///   - others: The other planes.
    /// - Returns: The corners, counterclockwise from the front, or fewer than three when nothing is left.
    private static func polygon(on plane: FacePlane, cutBy others: some Sequence<FacePlane>) -> [MapPoint] {
        var corners = square(on: plane)
        for other in others {
            corners = clip(corners, behind: other)
            if corners.count < 3 { return [] }
        }
        return withoutRepeats(corners)
    }

    /// Makes a square on a plane that is larger than any map (`BaseWindingForPlane`).
    ///
    /// - Parameter plane: The plane.
    /// - Returns: The corners, counterclockwise from the front.
    private static func square(on plane: FacePlane) -> [MapPoint] {
        let normal = plane.normal
        let isFlat = abs(normal.z) > abs(normal.x) && abs(normal.z) > abs(normal.y)
        let rough = isFlat ? MapPoint(1, 0, 0) : MapPoint(0, 0, 1)
        let up = (rough - normal * rough.dot(normal)).unit ?? rough
        let right = up.cross(normal) * farthest * 2
        let center = normal * plane.distance
        let top = up * farthest * 2
        return [center - right + top, center - right - top, center + right - top, center + right + top]
    }

    /// Cuts off the part of a polygon in front of a plane (`ChopWindingInPlace`).
    ///
    /// - Parameters:
    ///   - corners: The polygon.
    ///   - plane: The plane.
    /// - Returns: The rest, with a corner wherever an edge crosses the plane.
    private static func clip(_ corners: [MapPoint], behind plane: FacePlane) -> [MapPoint] {
        let heights = corners.map(plane.height)
        guard heights.contains(where: { $0 > 0 }) else { return corners }
        var result: [MapPoint] = []
        result.reserveCapacity(corners.count + 1)
        for (index, corner) in corners.enumerated() {
            let next = index + 1 == corners.count ? 0 : index + 1
            let (height, nextHeight) = (heights[index], heights[next])
            if height <= 0 { result.append(corner) }
            guard height * nextHeight < 0 else { continue }
            var crossing = corner + (corners[next] - corner) * (height / (height - nextHeight))
            // On a plane along an axis the crossing is exact, so neighbouring faces share it to the last digit.
            for axis in 0..<3 where abs(plane.normal[axis]) == 1 {
                crossing[axis] = plane.distance * plane.normal[axis]
            }
            result.append(crossing)
        }
        return result
    }

    /// Drops corners that all but repeat the one before, which cuts through a corner leave.
    ///
    /// - Parameter corners: The polygon.
    /// - Returns: The corners at least a thousandth of a unit apart.
    private static func withoutRepeats(_ corners: [MapPoint]) -> [MapPoint] {
        var result: [MapPoint] = []
        result.reserveCapacity(corners.count)
        for corner in corners where result.last.map({ ($0 - corner).length > 0.001 }) ?? true { result.append(corner) }
        while result.count > 1, let first = result.first, let last = result.last, (first - last).length <= 0.001 {
            result.removeLast()
        }
        return result
    }
}
