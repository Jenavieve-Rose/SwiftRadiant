// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SnapVector, SnapPlane, PlaneEqual and MapPlaneFromPoints, id's q3map/map.c
public import RadiantMap

/// The plane a brush's face lies on, facing out of the brush.
public struct FacePlane: Equatable, Sendable {
    /// How close two normals must be to count as one (`NORMAL_EPSILON`).
    static let normalEpsilon = 0.00001

    /// How close two distances must be to count as one (`DIST_EPSILON`).
    static let distanceEpsilon = 0.01

    /// The direction the face looks in, one unit long.
    public let normal: SIMD3<Double>

    /// The plane's distance from the map's origin along ``normal``.
    public let distance: Double

    /// The axis that a standard texture is laid along: 0, 1 or 2 for x, y or z.
    ///
    /// It is the one the face looks at most. See ``nearestAxis(to:)`` for ties.
    let textureAxis: Int

    /// Creates a plane.
    ///
    /// - Parameters:
    ///   - normal: The direction it faces, one unit long.
    ///   - distance: Its distance from the origin.
    public init(normal: SIMD3<Double>, distance: Double) {
        self.init(normal: normal, distance: distance, textureAxis: Self.nearestAxis(to: SIMD3<Float>(normal)))
    }

    /// Creates a plane whose texture axis is known.
    ///
    /// - Parameters:
    ///   - normal: The direction it faces, one unit long.
    ///   - distance: Its distance from the origin.
    ///   - textureAxis: The axis that a standard texture is laid along.
    private init(normal: SIMD3<Double>, distance: Double, textureAxis: Int) {
        self.normal = normal
        self.distance = distance
        self.textureAxis = textureAxis
    }

    /// Creates the plane of a face, or returns `nil` when its three points lie on one line.
    ///
    /// Most of the compilers turn a normal that is almost along an axis onto it, and make a distance that is almost
    /// whole so. They do it after working out the distance. A wall far from the map's origin that leans by less than a
    /// quarter of a degree therefore moves, by up to a few units. The editor shows it where the game will have it.
    ///
    /// - Parameters:
    ///   - points: The face's points.
    ///   - snaps: `true` for a game whose compiler does this; otherwise, the plane stays as the points give it.
    public init?(_ points: MapPlanePoints, snaps: Bool = true) {
        guard var normal = (points.first - points.second).cross(points.third - points.second).unit else { return nil }
        var distance = points.first.dot(normal)
        let compiled = Self.compiledNormal(points)
        if snaps {
            // The compiler's own `Float` normal decides, as a wall right at the limit would otherwise snap in one only.
            for axis in 0..<3 where Double(abs(abs(compiled[axis]) - 1)) < Self.normalEpsilon {
                let sign = normal[axis] < 0 ? -1.0 : 1.0
                normal = .zero
                normal[axis] = sign
                break
            }
            let whole = distance.rounded()
            if abs(distance - whole) < Self.distanceEpsilon { distance = whole }
        }
        self.init(normal: normal, distance: distance, textureAxis: Self.nearestAxis(to: compiled))
    }

    /// Returns a face's normal as the compilers work it out.
    ///
    /// They work in `Float`, and round after each step. For a face at 45 degrees that decides the axis its texture is
    /// laid along, and for one that is almost along an axis whether it is put there. So the steps are the same here
    /// (`CrossProduct` and `VectorNormalize`, `common/mathlib.c`).
    ///
    /// - Parameter points: The face's points.
    /// - Returns: The normal.
    private static func compiledNormal(_ points: MapPlanePoints) -> SIMD3<Float> {
        let middle = SIMD3<Float>(points.second)
        let first = SIMD3<Double>(SIMD3<Float>(points.first) - middle)
        let second = SIMD3<Double>(SIMD3<Float>(points.third) - middle)
        let cross = SIMD3<Double>(SIMD3<Float>(first.cross(second)))
        let inverse = 1 / Float(cross.length)
        return SIMD3<Float>(cross * Double(inverse))
    }

    /// Returns the axis a face looks at most (`TextureAxisFromPlane`).
    ///
    /// When it looks at two alike, z wins, then x.
    ///
    /// - Parameter normal: The direction the face looks in.
    /// - Returns: 0, 1 or 2 for x, y or z.
    private static func nearestAxis(to normal: SIMD3<Float>) -> Int {
        let size = SIMD3(abs(normal.x), abs(normal.y), abs(normal.z))
        if size.z >= size.x && size.z >= size.y { return 2 }
        return size.x >= size.y ? 0 : 1
    }

    /// The same plane facing the other way.
    public var reversed: FacePlane {
        FacePlane(normal: -normal, distance: -distance, textureAxis: textureAxis)
    }

    /// Returns a point's height above the plane, which is negative behind it.
    ///
    /// - Parameter point: The point.
    /// - Returns: The height in the map's units.
    public func height(of point: MapPoint) -> Double { point.dot(normal) - distance }

    /// Returns `true` if another plane is this one within the compilers' tolerance; otherwise, `false`.
    ///
    /// - Parameter other: The other plane.
    /// - Returns: `true` if they are the same plane, facing the same way.
    func isSame(as other: FacePlane) -> Bool {
        let difference = normal - other.normal
        return abs(difference.x) < Self.normalEpsilon && abs(difference.y) < Self.normalEpsilon
            && abs(difference.z) < Self.normalEpsilon && abs(distance - other.distance) < Self.distanceEpsilon
    }
}
