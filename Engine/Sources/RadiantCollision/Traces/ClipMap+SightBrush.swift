// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_SightTraceThroughBrush, the reference's engine/qcommon/cm_trace.c; CM_TraceThroughFence
// (cm_fencemask.c), which is always true for version 12 maps
import RadiantFoundation

extension ClipMap {
    /// Returns `true` if a brush does not block the sight trace (`CM_SightTraceThroughBrush`).
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - work: The trace.
    /// - Returns: `true` if the way passes the brush.
    func sightTraceThroughBrush(_ brush: TraceBrush, _ work: TraceWork) -> Bool {
        guard brush.sideCount != 0 else { return true }
        guard !brush.contents.contains(.fence) || !work.isPoint else {
            return sightTraceThroughFence(brush, work)
        }
        var crossing = BrushCrossing()
        var startOut = false
        for side in 0..<brush.sideCount {
            let plane = sidePlane(brush, side)
            let distance = work.adjustedDistance(plane)
            let d1 = work.start.dot(plane.normal) - distance
            let d2 = work.end.dot(plane.normal) - distance
            // if it doesn't cross the plane, the plane isn't relevent
            if d1 <= 0, d2 <= 0 { continue }
            if d1 > 0 {
                startOut = true
                // if completely in front of face, no intersection with the entire brush
                if d2 >= 0.125 || d2 >= d1 { return true }
            }
            crossing.cross(d1, d2, side: side)
        }
        // all planes have been checked, and the trace was not completely outside the brush
        guard startOut else { return false }  // original point was inside brush
        return !(crossing.enter <= crossing.leave && crossing.enter > -1)
    }

    /// Returns `true` if a fence brush does not block a point's sight trace (the `CONTENTS_FENCE` half of
    /// `CM_SightTraceThroughBrush`).
    ///
    /// Unlike the full trace, the sight trace does not ask whether the mask includes fences.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - work: The trace, a point's.
    /// - Returns: `true` if the way passes the brush.
    func sightTraceThroughFence(_ brush: TraceBrush, _ work: TraceWork) -> Bool {
        var crossing = BrushCrossing()
        var leaveSide = -1
        var backFraction: Float = 1
        for side in 0..<brush.sideCount {
            let plane = sidePlane(brush, side)
            let distance = plane.distance - work.offset(plane.signBits).dot(plane.normal)
            let d1 = work.start.dot(plane.normal) - distance
            let d2 = work.end.dot(plane.normal) - distance
            if d1 <= 0, d2 <= 0 { continue }
            if d1 > 0, d2 >= 0.125 || d2 >= d1 { return true }
            if crossing.cross(d1, d2, side: side) {
                leaveSide = side
                backFraction = Float((Double(d1) - ClipBounds.surfaceClipEpsilon) / Double(d1 - d2))
            }
        }
        guard crossing.enter <= crossing.leave else { return true }
        if crossing.enter > -1, crossing.enter < work.trace.fraction, crossing.enterSide >= 0 { return false }
        let backSide = leaveSide >= 0 && brushSides[brush.firstSide + leaveSide].surfaceFlags.contains(.backSide)
        return !(backFraction < 1 && backSide && backFraction < work.trace.fraction)
    }
}
