// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

// Follows: engine/qcommon/cm_patch.c:CM_FindPlane, CM_FindPlane2, CM_PlaneEqual, CM_PointOnPlaneSide,
// CM_PlaneFromPoints, CM_SnapVector

/// The side of a plane a point is on, to within `PLANE_TRI_EPSILON` (`SIDE_FRONT` and the rest,
/// `cm_polylib.h`).
enum PatchPlaneSide {
    /// More than 0.1 in front.
    case front

    /// More than 0.1 behind.
    case back

    /// Within 0.1 of the plane, or no plane at all.
    case on
}

/// The planes of one patch while its collision is made, each kept once (`planes` and `numPlanes`, `cm_patch.c`).
///
/// ```swift
/// var table = PatchPlaneTable()
/// let index = try table.findPlane(p1, p2, p3)
/// ```
struct PatchPlaneTable {
    /// The most planes one patch can have (`MAX_PATCH_PLANES`, `cm_patch.h`).
    static let maximumCount = 6144

    /// The planes in the order they were added.
    private(set) var planes: [Plane] = []

    /// Returns the plane of a triangle, adding it unless a plane facing the same way already holds all three
    /// points to within `PLANE_TRI_EPSILON` (`CM_FindPlane`, `cm_patch.c`).
    ///
    /// - Parameters:
    ///   - p1: The first corner.
    ///   - p2: The second corner.
    ///   - p3: The third corner.
    /// - Returns: The plane's index, or −1 when the triangle has no area.
    /// - Throws: `EngineError.drop("MAX_PATCH_PLANES")` when the table is full.
    mutating func findPlane(_ p1: Vector3, _ p2: Vector3, _ p3: Vector3) throws(EngineError) -> Int {
        guard let plane = Self.plane(through: p1, p2, p3) else { return -1 }
        for (index, candidate) in planes.enumerated() {
            if PatchMath.dot(plane.normal, candidate.normal) < 0 { continue }  // allow backwards planes?
            if !Self.isOn(p1, candidate) || !Self.isOn(p2, candidate) || !Self.isOn(p3, candidate) { continue }
            return index
        }
        return try append(plane)
    }

    /// Returns a plane that equals one in the table or its opposite, adding it when none does
    /// (`CM_FindPlane2`, `cm_patch.c`).
    ///
    /// - Parameters:
    ///   - normal: The plane's normal.
    ///   - distance: The plane's distance.
    /// - Returns: The index, and whether the plane found faces the other way.
    /// - Throws: `EngineError.drop("MAX_PATCH_PLANES")` when the table is full.
    mutating func findPlane2(normal: Vector3, distance: Float) throws(EngineError) -> (index: Int, flipped: Bool) {
        for (index, candidate) in planes.enumerated() {
            if let flipped = Self.planeEqual(candidate, normal: normal, distance: distance) {
                return (index, flipped)
            }
        }
        return (try append(Plane(normal: normal, distance: distance)), false)
    }

    /// Returns the side of a plane in the table a point is on (`CM_PointOnPlaneSide`, `cm_patch.c`).
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - index: The plane's index, or −1 for none, which counts as on.
    /// - Returns: The side.
    func side(of point: Vector3, plane index: Int) -> PatchPlaneSide {
        if index == -1 { return .on }
        let plane = planes[index]
        let d = Double(PatchMath.dot(point, plane.normal) - plane.distance)
        if d > 0.1 { return .front }
        if d < -0.1 { return .back }
        return .on
    }

    /// Returns whether a plane equals another or its opposite to within `NORMAL_EPSILON` and `DIST_EPSILON`
    /// (`CM_PlaneEqual`, `cm_patch.c`).
    ///
    /// - Parameters:
    ///   - p: The plane in the table.
    ///   - normal: The other plane's normal.
    ///   - distance: The other plane's distance.
    /// - Returns: `false` when they are equal, `true` when `p` equals the opposite, `nil` when neither.
    static func planeEqual(_ p: Plane, normal: Vector3, distance: Float) -> Bool? {
        if isClose(p, normal: normal, distance: distance) { return false }
        if isClose(p, normal: normal.negated, distance: -distance) { return true }
        return nil
    }

    /// Returns the plane through three points (`CM_PlaneFromPoints`, `cm_patch.c`).
    ///
    /// The normal is `(c − a) × (b − a)` normalised as `VectorNormalize` does, so a very short one is kept as it
    /// is; only an exactly zero one fails.
    ///
    /// - Parameters:
    ///   - a: The first point.
    ///   - b: The second point.
    ///   - c: The third point.
    /// - Returns: The plane, or `nil` when the points are on one line.
    static func plane(through a: Vector3, _ b: Vector3, _ c: Vector3) -> Plane? {
        var normal = PatchMath.cross(c - a, b - a)
        if PatchMath.normalize(&normal) == 0 { return nil }
        return Plane(normal: normal, distance: PatchMath.dot(a, normal))
    }

    /// Turns a direction within `NORMAL_EPSILON` of an axis into that axis exactly (`CM_SnapVector`).
    ///
    /// - Parameter normal: The direction.
    static func snap(_ normal: inout Vector3) {
        for axis in 0..<3 {
            if Double(abs(normal[axis] - 1)) < 0.0001 {
                normal = .zero
                normal[axis] = 1
                return
            }
            if Double(abs(normal[axis] - -1)) < 0.0001 {
                normal = .zero
                normal[axis] = -1
                return
            }
        }
    }

    /// Returns whether a point is within `PLANE_TRI_EPSILON` of a plane.
    private static func isOn(_ point: Vector3, _ plane: Plane) -> Bool {
        let d = Double(PatchMath.dot(point, plane.normal) - plane.distance)
        return !(d < -0.1 || d > 0.1)
    }

    /// Returns whether every number of two planes is within its epsilon.
    private static func isClose(_ p: Plane, normal: Vector3, distance: Float) -> Bool {
        Double(abs(p.normal.x - normal.x)) < 0.0001 && Double(abs(p.normal.y - normal.y)) < 0.0001
            && Double(abs(p.normal.z - normal.z)) < 0.0001 && Double(abs(p.distance - distance)) < 0.02
    }

    /// Adds a plane and returns its index.
    private mutating func append(_ plane: Plane) throws(EngineError) -> Int {
        guard planes.count < Self.maximumCount else { throw .drop("MAX_PATCH_PLANES") }
        planes.append(plane)
        return planes.count - 1
    }
}
