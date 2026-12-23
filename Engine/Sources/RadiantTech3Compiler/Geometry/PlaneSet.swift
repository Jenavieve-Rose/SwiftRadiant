// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: PlaneEqual, AddPlaneToHash, CreateNewFloatPlane, SnapVector, SnapPlane, FindFloatPlane and
// MapPlaneFromPoints, id's q3map/map.c

/// A plane of the compile (`plane_t`).
struct GeometryPlane: Equatable, Sendable {
    /// The unit normal.
    var normal: Vec3

    /// The distance from the origin along the normal.
    var distance: Float

    /// 0, 1 or 2 for a plane along that axis, else 3 (`PlaneTypeForNormal`).
    var type: Int
}

/// Every plane of the compile, in pairs that face opposite ways, with q3map's hash for finding them
/// (`mapplanes[]` and `planehash[]`).
///
/// Plane `n ^ 1` is plane `n` turned around. Lookups snap near-axial normals and near-integer distances
/// first, so brushes that share a plane share its number.
struct PlaneSet: Sendable {
    /// How close two normals' components must be to count as one (`NORMAL_EPSILON`).
    static let normalEpsilon: Float = 0.00001

    /// How close two distances must be to count as one (`DIST_EPSILON`).
    static let distanceEpsilon: Float = 0.01

    /// The number of hash chains (`PLANE_HASHES`).
    static let hashCount = 1024

    /// The planes, in pairs.
    private(set) var planes: [GeometryPlane] = []

    /// The newest plane in each hash chain, or -1.
    private var chainHeads = [Int](repeating: -1, count: PlaneSet.hashCount)

    /// The next older plane in the same chain for each plane, or -1 (`hash_chain`).
    private var chainNext: [Int] = []

    /// The number of planes.
    var count: Int { planes.count }

    /// The plane with a number.
    ///
    /// - Parameter index: The plane's number.
    subscript(index: Int) -> GeometryPlane { planes[index] }

    /// The number of the plane with this normal and distance, made if there is none (`FindFloatPlane`).
    ///
    /// - Parameters:
    ///   - normal: The unit normal.
    ///   - distance: The distance.
    /// - Returns: The plane's number.
    mutating func find(normal: Vec3, distance: Float) -> Int {
        var normal = normal
        var distance = distance
        Self.snap(normal: &normal, distance: &distance)
        let hash = Self.hash(distance)
        for offset in -1...1 {
            var index = chainHeads[(hash + offset) & (Self.hashCount - 1)]
            while index >= 0 {
                if Self.isEqual(planes[index], normal: normal, distance: distance) { return index }
                index = chainNext[index]
            }
        }
        return create(normal: normal, distance: distance)
    }

    /// The plane through three points, the normal `(p0 − p1) × (p2 − p1)` (`MapPlaneFromPoints`).
    ///
    /// Each step is evaluated wide and stored as `float`, as id's `float` code runs on an x87: the differences,
    /// the cross product, `VectorNormalize`'s length and its reciprocal, the normal, then the distance. That
    /// gives every plane of `swamp1.bsp` (14126 of 14126) and all of `homes2evil.bsp` but its two moved models'
    /// to the bit; keeping the whole sum in `double` and rounding once matched under half.
    ///
    /// - Parameters:
    ///   - p0: The first point.
    ///   - p1: The second point.
    ///   - p2: The third point.
    /// - Returns: The plane's number.
    mutating func find(points p0: Vec3, _ p1: Vec3, _ p2: Vec3) -> Int {
        let normal = GeometryMath.normalize(GeometryMath.cross(p0 - p1, p2 - p1)).vector
        return find(normal: normal, distance: GeometryMath.dot(p0, normal))
    }

    /// Whether a plane matches a normal and distance within the epsilons (`PlaneEqual`).
    ///
    /// - Parameters:
    ///   - plane: The plane.
    ///   - normal: The normal.
    ///   - distance: The distance.
    /// - Returns: Whether they are the same plane.
    static func isEqual(_ plane: GeometryPlane, normal: Vec3, distance: Float) -> Bool {
        abs(plane.normal.x - normal.x) < normalEpsilon && abs(plane.normal.y - normal.y) < normalEpsilon
            && abs(plane.normal.z - normal.z) < normalEpsilon && abs(plane.distance - distance) < distanceEpsilon
    }

    /// Snaps a normal within the epsilon of an axis onto it (`SnapVector`).
    ///
    /// - Parameter normal: The normal to snap.
    static func snap(normal: inout Vec3) {
        for axis in 0..<3 {
            if abs(normal[axis] - 1) < normalEpsilon {
                normal = .zero
                normal[axis] = 1
                return
            }
            if abs(normal[axis] - -1) < normalEpsilon {
                normal = .zero
                normal[axis] = -1
                return
            }
        }
    }

    /// Snaps the normal and a distance within the epsilon of an integer (`SnapPlane`).
    ///
    /// - Parameters:
    ///   - normal: The normal to snap.
    ///   - distance: The distance to snap.
    private static func snap(normal: inout Vec3, distance: inout Float) {
        snap(normal: &normal)
        let rounded = GeometryMath.rint(distance)
        if abs(distance - rounded) < distanceEpsilon { distance = rounded }
    }

    /// The hash chain of a distance: `(int)fabs(dist) / 8`, masked.
    ///
    /// - Parameter distance: The distance.
    /// - Returns: The chain.
    private static func hash(_ distance: Float) -> Int {
        (Int(abs(distance)) / 8) & (hashCount - 1)
    }

    /// Adds a plane and its reverse, the axial one facing positive first (`CreateNewFloatPlane`).
    ///
    /// - Parameters:
    ///   - normal: The normal.
    ///   - distance: The distance.
    /// - Returns: The number of the plane with this normal.
    private mutating func create(normal: Vec3, distance: Float) -> Int {
        let type = GeometryMath.planeType(normal)
        var plane = GeometryPlane(normal: normal, distance: distance, type: type)
        var flipped = GeometryPlane(normal: Vec3.zero - normal, distance: -distance, type: type)
        let isFlipped = type < 3 && (normal.x < 0 || normal.y < 0 || normal.z < 0)
        if isFlipped { swap(&plane, &flipped) }
        for added in [plane, flipped] {
            let chain = Self.hash(added.distance)
            planes.append(added)
            chainNext.append(chainHeads[chain])
            chainHeads[chain] = planes.count - 1
        }
        return isFlipped ? planes.count - 1 : planes.count - 2
    }
}
