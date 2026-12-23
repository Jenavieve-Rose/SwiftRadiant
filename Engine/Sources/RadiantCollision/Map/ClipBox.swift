// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_InitBoxHull, CM_TempBoxModel, BOX_MODEL_HANDLE and CM_InlineModel, the reference's
// engine/qcommon/cm_load.c and cm_local.h
public import RadiantBSP
public import RadiantFoundation

/// A number that names a model to collide with (`clipHandle_t`).
///
/// 0 is the world, 1 and up the map's submodels, and ``box`` the temporary box. The numbers are the
/// reference's, so they can be stored and sent as it stores and sends them.
public struct ClipModelHandle: RawRepresentable, Hashable, Sendable {
    /// The number.
    public let rawValue: Int

    /// Creates a handle from its number.
    ///
    /// - Parameter rawValue: The number.
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// The world.
    public static let world = ClipModelHandle(rawValue: 0)

    /// The temporary box (`BOX_MODEL_HANDLE`, `MAX_SUBMODELS - 1`).
    public static let box = ClipModelHandle(rawValue: ClipMap.maxModels - 1)
}

/// The temporary box that entities without brushes collide as (`CM_TempBoxModel`).
///
/// The reference keeps one box in its global clip map and rewrites its twelve plane distances before each use.
/// Here the box is a value the caller makes and passes with ``ClipModelHandle/box``, so tasks can each use their
/// own. Its brush and sides sit at the end of ``ClipMap/brushes`` and ``ClipMap/brushSides`` with planes whose
/// distances are zero; a query on the box takes the distances from ``plane(_:)`` instead.
///
/// ```swift
/// let box = ClipBox(mins: Vector3(-16, -16, 0), maxs: Vector3(16, 16, 72), contents: .body)
/// let inside = try map.pointContents(point, model: .box, box: box)
/// ```
public struct ClipBox: Equatable, Sendable {
    /// The least corner.
    public var mins: Vector3
    /// The greatest corner.
    public var maxs: Vector3
    /// What the box is made of.
    public var contents: ContentFlags

    /// Creates a box.
    ///
    /// - Parameters:
    ///   - mins: The least corner.
    ///   - maxs: The greatest corner.
    ///   - contents: What it is made of.
    public init(mins: Vector3, maxs: Vector3, contents: ContentFlags) {
        self.mins = mins
        self.maxs = maxs
        self.contents = contents
    }

    /// The box as a map leaves it before any caller sets it: zero size, ``FAKKAssets/ContentFlags/boundingBox``
    /// contents (`CM_InitBoxHull`).
    public static let initial = ClipBox(mins: .zero, maxs: .zero, contents: .boundingBox)

    /// The number of the box's planes (`BOX_PLANES`).
    public static let planeCount = 12

    /// The number of the box's sides (`BOX_SIDES`).
    public static let sideCount = 6

    /// Returns one of the box's twelve planes, with the distance `CM_TempBoxModel` gives it.
    ///
    /// Plane `2 × i` faces along axis `i / 2` and plane `2 × i + 1` against it; planes 0, 4 and 8 lie at the
    /// greatest corner, 2, 6 and 10 at the least.
    ///
    /// - Parameter index: The plane, 0 to 11.
    /// - Returns: The plane.
    public func plane(_ index: Int) -> ClipPlane {
        let axis = index >> 2
        let corner = (index >> 1) & 1 == 0 ? maxs[axis] : mins[axis]
        var plane = Self.templatePlane(index)
        plane.distance = index & 1 == 0 ? corner : -corner
        return plane
    }

    /// Returns the plane of one of the box's six sides (`CM_InitBoxHull`: side `i` uses plane `2i + (i & 1)`).
    ///
    /// - Parameter side: The side, 0 to 5.
    /// - Returns: The plane.
    public func sidePlane(_ side: Int) -> ClipPlane {
        plane(side * 2 + (side & 1))
    }

    /// Returns one of the box's planes with distance zero, as `CM_InitBoxHull` sets it up.
    ///
    /// - Parameter index: The plane, 0 to 11.
    /// - Returns: The plane: a positive axis of type `axis`, or a negative one of type `3 + axis`.
    static func templatePlane(_ index: Int) -> ClipPlane {
        let axis = index >> 2
        var normal = Vector3.zero
        if index & 1 == 0 {
            normal[axis] = 1
            return ClipPlane(normal: normal, distance: 0, type: UInt8(axis), signBits: 0)
        }
        normal[axis] = -1
        return ClipPlane(normal: normal, distance: 0, type: UInt8(3 + axis), signBits: UInt8(1 << axis))
    }

    /// Returns the contents of the box at a point, as `CM_PointContents` finds them for the box model.
    ///
    /// - Parameter point: The point.
    /// - Returns: ``contents`` if the point is inside, else none.
    func contents(at point: Vector3) -> ContentFlags {
        guard ClipBounds.contain(mins: mins, maxs: maxs, point: point) else { return [] }
        for side in 0..<Self.sideCount {
            let plane = sidePlane(side)
            if point.dot(plane.normal) > plane.distance { return [] }
        }
        return contents
    }
}
