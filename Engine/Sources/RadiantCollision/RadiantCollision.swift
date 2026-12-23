// SPDX-License-Identifier: GPL-2.0-or-later
//
// RadiantCollision
//
// The world as things collide with it: the clip map built from a version 12 map (`cm_load.c`), with a collider
// for each curved surface (`cm_patch.c`, `cm_polylib.c`, in Patches/); the point, box, visibility and area
// queries on it (`cm_test.c`); and the traces (`cm_trace.c` and the trace half of `cm_patch.c`, in Traces/):
// box, capsule and point sweeps through brushes and curves, position tests, sight traces, traces through moved
// and turned models, and a batch stage that runs traces in parallel with the same results as one after another.
//
// `ClipMap` never changes once built, so any number of tasks can query it at once. What changes while a game
// runs is kept apart: the doors between areas in `AreaPortals`, the temporary box in `ClipBox`, and the marks
// and scratch a trace reuses in `TraceContext` (with `ClipVisitMarks`), which the caller owns, so a trace
// allocates nothing.
//
// Version 12 maps have no terrain, no side equations and no fence-mask images (cm_load.c, "FAKK2 MAPS"), so
// the terrain collision of the reference's engine (`cm_terrain.c`, design chunk 4.3) never runs for them and is
// not ported, and a fence brush stops every point trace whose mask asks for fences. The reference's
// capsule-against-capsule functions (`CM_TraceCapsuleThroughCapsule` and the rest) are never called and are not
// ported either.
// Floating-point work keeps the C's order of operations and precision, and never fuses a multiply and an add.
//
// Follows: CM_BoundsIntersect and CM_BoundsIntersectPoint, the reference's engine/qcommon/cm_test.c
public import RadiantBSP
import RadiantFoundation

extension ContentFlags {
    /// The contents of a temporary box hull until a caller gives it others (`CONTENTS_BBOX`).
    ///
    /// The reference's engine header names bit 8 so; Ritual's game headers leave it unnamed.
    public static let boundingBox = ContentFlags(rawValue: 0x100)

    /// The contents that make a curved surface collide (`CONTENTS_SOLID | MASK_CLIP`, `CMod_LoadPatches`).
    ///
    /// `MASK_CLIP` is bits 16 to 19 in the reference's engine header (player, monster, camera and weapon clip
    /// in Ritual's names).
    public static let patchCollision = ContentFlags(rawValue: 0x1 | 0xF_0000)
}

/// Bounds tests shared by the point queries and traces (`CM_BoundsIntersect`, `CM_BoundsIntersectPoint`).
///
/// `SURFACE_CLIP_EPSILON` is the C literal `0.125`, a `double`, so each comparison is made in double precision,
/// as the C promotes it.
enum ClipBounds {
    /// The distance traces keep from surfaces (`SURFACE_CLIP_EPSILON`, `cm_local.h`).
    static let surfaceClipEpsilon = 0.125

    /// Returns `true` if two boxes overlap or lie within ``surfaceClipEpsilon`` of each other
    /// (`CM_BoundsIntersect`, `cm_test.c`).
    ///
    /// - Parameters:
    ///   - mins: The first box's least corner.
    ///   - maxs: The first box's greatest corner.
    ///   - mins2: The second box's least corner.
    ///   - maxs2: The second box's greatest corner.
    /// - Returns: `true` if they touch.
    static func intersect(mins: Vector3, maxs: Vector3, mins2: Vector3, maxs2: Vector3) -> Bool {
        for axis in 0..<3 where Double(maxs[axis]) < Double(mins2[axis]) - surfaceClipEpsilon {
            return false
        }
        for axis in 0..<3 where Double(mins[axis]) > Double(maxs2[axis]) + surfaceClipEpsilon {
            return false
        }
        return true
    }

    /// Returns `true` if a point lies in a box grown by ``surfaceClipEpsilon`` (`CM_BoundsIntersectPoint`).
    ///
    /// - Parameters:
    ///   - mins: The box's least corner.
    ///   - maxs: The box's greatest corner.
    ///   - point: The point.
    /// - Returns: `true` if the point is inside.
    static func contain(mins: Vector3, maxs: Vector3, point: Vector3) -> Bool {
        for axis in 0..<3 where Double(maxs[axis]) < Double(point[axis]) - surfaceClipEpsilon {
            return false
        }
        for axis in 0..<3 where Double(mins[axis]) > Double(point[axis]) + surfaceClipEpsilon {
            return false
        }
        return true
    }
}
