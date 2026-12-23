// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_TraceThroughBrush, the reference's engine/qcommon/cm_trace.c; CM_TraceThroughFence
// (cm_fencemask.c), which is always true for version 12 maps
import RadiantBSP
import RadiantFoundation

extension ContentFlags {
    /// Brushes that a point's trace passes unless its mask asks for them (`CONTENTS_FENCE`, bit 13).
    ///
    /// The reference's engine header names the bit so; Ritual's game headers leave it unnamed.
    static let fence = ContentFlags(rawValue: 0x2000)
}

extension SurfaceFlags {
    /// A side whose back stops a point's trace through a fence brush (`SURF_BACKSIDE`, bit 28).
    static let backSide = SurfaceFlags(rawValue: 0x1000_0000)
}

/// A brush as a trace sees it: the map's, or the box hull's standing for a ``ClipBox``.
struct TraceBrush {
    /// What the brush is made of.
    let contents: ContentFlags
    /// The least corner (`bounds[0]`).
    let mins: Vector3
    /// The greatest corner (`bounds[1]`).
    let maxs: Vector3
    /// The first of its sides in ``ClipMap/brushSides``.
    let firstSide: Int
    /// How many sides it has (`numsides`).
    let sideCount: Int
    /// The temporary box whose planes the sides have, or `nil` for one of the map's brushes.
    let box: ClipBox?
}

/// The latest entry and earliest exit a trace makes through a brush's planes.
struct BrushCrossing {
    /// The latest time the trace crosses a plane towards the inside (`enterFrac`).
    var enter: Float = -1
    /// The earliest time it crosses one towards the outside (`leaveFrac`).
    var leave: Float = 1
    /// The index within the brush of the side it enters by (`leadside`), or -1.
    var enterSide = -1

    /// The entry raised to 0 if it is before the start (`if (enterFrac < 0) enterFrac = 0`).
    var clampedEnter: Float { enter < 0 ? 0 : enter }

    /// Notes where the trace crosses a plane it does not stay in front of.
    ///
    /// The fractions are worked out in double precision, as the C promotes them for `SURFACE_CLIP_EPSILON`.
    ///
    /// - Parameters:
    ///   - d1: The start's distance in front of the plane.
    ///   - d2: The end's distance.
    ///   - side: The side's index within the brush.
    /// - Returns: `true` if the crossing set a new earliest exit.
    @discardableResult
    mutating func cross(_ d1: Float, _ d2: Float, side: Int) -> Bool {
        let epsilon = ClipBounds.surfaceClipEpsilon
        if d1 > d2 {  // enter
            var fraction = Float((Double(d1) - epsilon) / Double(d1 - d2))
            if fraction < 0 { fraction = 0 }
            if fraction > enter {
                enter = fraction
                enterSide = side
            }
            return false
        }
        // leave
        var fraction = Float((Double(d1) + epsilon) / Double(d1 - d2))
        if fraction > 1 { fraction = 1 }
        guard fraction < leave else { return false }
        leave = fraction
        return true
    }
}

extension ClipMap {
    /// Returns a brush as a trace sees it, the box hull's taking the temporary box's bounds and contents
    /// (`CM_TempBoxModel`).
    ///
    /// - Parameters:
    ///   - index: The brush's index in ``brushes``.
    ///   - box: The temporary box.
    /// - Returns: The brush.
    func traceBrush(_ index: Int, box: ClipBox) -> TraceBrush {
        let brush = brushes[index]
        guard isBoxBrush(index) else {
            return TraceBrush(
                contents: brush.contents, mins: brush.mins, maxs: brush.maxs, firstSide: brush.firstSide,
                sideCount: brush.sideCount, box: nil)
        }
        return TraceBrush(
            contents: box.contents, mins: box.mins, maxs: box.maxs, firstSide: brush.firstSide,
            sideCount: brush.sideCount, box: box)
    }

    /// Returns the plane of one of a brush's sides.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - side: The side's index within the brush.
    /// - Returns: The plane.
    func sidePlane(_ brush: TraceBrush, _ side: Int) -> ClipPlane {
        if let box = brush.box { return box.sidePlane(side) }
        return planes[brushSides[brush.firstSide + side].plane]
    }

    /// Sweeps the trace through one brush, keeping the hit if it is the nearest yet (`CM_TraceThroughBrush`).
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - work: The trace.
    func traceThroughBrush(_ brush: TraceBrush, _ work: inout TraceWork) {
        guard brush.sideCount != 0 else { return }
        guard !brush.contents.contains(.fence) || !work.isPoint else {
            traceThroughFence(brush, &work)
            return
        }
        // compare the trace against all planes of the brush: find the latest time the trace crosses a plane
        // towards the interior and the earliest time the trace crosses a plane towards the exterior
        var crossing = BrushCrossing()
        var getOut = false
        var startOut = false
        for side in 0..<brush.sideCount {
            let plane = sidePlane(brush, side)
            let distance = work.adjustedDistance(plane)
            let d1 = work.start.dot(plane.normal) - distance
            let d2 = work.end.dot(plane.normal) - distance
            // if it doesn't cross the plane, the plane isn't relevent
            if d1 <= 0, d2 <= 0 { continue }
            if d2 > 0 { getOut = true }  // endpoint is not in solid
            if d1 > 0 {
                startOut = true
                // if completely in front of face, no intersection with the entire brush
                if d2 >= 0.125 || d2 >= d1 { return }
            }
            crossing.cross(d1, d2, side: side)
        }
        // all planes have been checked, and the trace was not completely outside the brush
        guard startOut else {  // original point was inside brush
            work.trace.startSolid = true
            if !getOut {
                work.trace.fraction = 0
                work.trace.allSolid = true
            }
            return
        }
        guard crossing.enter <= crossing.leave, crossing.enter > -1, crossing.enter < work.trace.fraction,
            crossing.enterSide >= 0
        else { return }
        hit(brush, side: crossing.enterSide, at: crossing.clampedEnter, &work)
    }

    /// Notes that the trace hits one of a brush's sides.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - side: The side's index within the brush.
    ///   - fraction: Where on the way.
    ///   - work: The trace.
    func hit(_ brush: TraceBrush, side: Int, at fraction: Float, _ work: inout TraceWork) {
        work.trace.fraction = fraction
        work.trace.plane = sidePlane(brush, side)
        work.trace.surfaceFlags = brushSides[brush.firstSide + side].surfaceFlags
        work.trace.contents = brush.contents
    }

    /// Sweeps a point through a fence brush, which stops it by its front or, where the side says so, its back
    /// (the `CONTENTS_FENCE` half of `CM_TraceThroughBrush`).
    ///
    /// Version 12 maps have no fence masks, so `CM_TraceThroughFence` lets every hit stand.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - work: The trace, a point's.
    func traceThroughFence(_ brush: TraceBrush, _ work: inout TraceWork) {
        guard work.contents.contains(.fence) else { return }
        var crossing = BrushCrossing()
        var leaveSide = -1
        var backFraction: Float = 1
        for side in 0..<brush.sideCount {
            let plane = sidePlane(brush, side)
            let distance = plane.distance - work.offset(plane.signBits).dot(plane.normal)
            let d1 = work.start.dot(plane.normal) - distance
            let d2 = work.end.dot(plane.normal) - distance
            if d1 <= 0, d2 <= 0 { continue }
            if d1 > 0, d2 >= 0.125 || d2 >= d1 { return }
            if crossing.cross(d1, d2, side: side) {
                leaveSide = side
                backFraction = Float((Double(d1) - ClipBounds.surfaceClipEpsilon) / Double(d1 - d2))
            }
        }
        guard crossing.enter <= crossing.leave else { return }
        if crossing.enter > -1, crossing.enter < work.trace.fraction, crossing.enterSide >= 0 {
            hit(brush, side: crossing.enterSide, at: crossing.clampedEnter, &work)
            return
        }
        guard backFraction < 1, leaveSide >= 0,
            brushSides[brush.firstSide + leaveSide].surfaceFlags.contains(.backSide),
            backFraction < work.trace.fraction
        else { return }
        hit(brush, side: leaveSide, at: backFraction, &work)
    }
}
