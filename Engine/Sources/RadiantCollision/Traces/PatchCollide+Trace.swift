// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_TracePointThroughPatchCollide, CM_CheckFacetPlane, CM_TraceThroughPatchCollide and
// CM_PositionTestInPatchCollide, the reference's engine/qcommon/cm_patch.c
import RadiantFoundation

/// A plane as the curve tests use it: a normal and a distance that can be turned round and pushed out
/// (`float plane[4]`).
struct FacetPlane {
    /// The normal (`plane[0..2]`).
    var normal: Vector3
    /// The distance (`plane[3]`).
    var distance: Float
}

/// The latest entry and earliest exit a box makes through a facet's planes.
///
/// They are `CM_CheckFacetPlane`'s `enterFrac` and `leaveFrac`.
struct FacetCrossing {
    /// The latest entry (`enterFrac`).
    var enter: Float = -1
    /// The earliest exit (`leaveFrac`).
    var leave: Float = 1

    /// Notes where the way crosses one of the facet's planes (`CM_CheckFacetPlane`).
    ///
    /// - Parameters:
    ///   - plane: The plane, already pushed out by the box.
    ///   - start: The way's start.
    ///   - end: The way's end.
    /// - Returns: `nil` when the way stays in front of the plane, so misses the facet; else whether the plane
    ///   set a new latest entry (`hit`).
    mutating func check(_ plane: FacetPlane, _ start: Vector3, _ end: Vector3) -> Bool? {
        let d1 = start.dot(plane.normal) - plane.distance
        let d2 = end.dot(plane.normal) - plane.distance
        // if completely in front of face, no intersection with the entire facet
        if d1 > 0, d2 >= 0.125 || d2 >= d1 { return nil }
        // if it doesn't cross the plane, the plane isn't relevent
        if d1 <= 0, d2 <= 0 { return false }
        let epsilon = ClipBounds.surfaceClipEpsilon
        if d1 > d2 {  // enter
            var fraction = Float((Double(d1) - epsilon) / Double(d1 - d2))
            if fraction < 0 { fraction = 0 }
            // always favor previous plane hits and thus also the surface plane hit
            guard fraction > enter else { return false }
            enter = fraction
            return true
        }
        // leave
        var fraction = Float((Double(d1) + epsilon) / Double(d1 - d2))
        if fraction > 1 { fraction = 1 }
        if fraction < leave { leave = fraction }
        return false
    }
}

extension PatchCollide {
    /// The fraction a point's way never reaches a plane at (`99999`).
    static let noIntersection: Float = 99999

    /// Sweeps a trace through the curve's facets, keeping the nearest hit (`CM_TraceThroughPatchCollide`).
    ///
    /// - Parameters:
    ///   - work: The trace.
    ///   - context: The caller's scratch, used for a point's trace.
    func trace(_ work: inout TraceWork, _ context: inout TraceContext) {
        guard !work.isPoint else {
            tracePoint(&work, &context.frontFacing, &context.intersections)
            return
        }
        var best = FacetPlane(normal: .zero, distance: 0)
        for facetIndex in facets.indices {
            let facet = facets[facetIndex]
            var crossing = FacetCrossing()
            let surface = planes[facet.surfacePlane]
            var plane = FacetPlane(normal: surface.normal, distance: surface.distance)
            plane.distance -= work.offset(surface.signBits).dot(plane.normal)
            guard let hit = crossing.check(plane, work.start, work.end) else { continue }
            if hit { best = plane }
            guard let hitBorder = traceBorders(facet, &crossing, &best, work) else { continue }
            // never clip against the back side
            if hitBorder == facet.borders.count - 1 { continue }
            if crossing.enter <= crossing.leave, crossing.enter >= 0, crossing.enter < work.trace.fraction {
                work.trace.fraction = crossing.enter
                work.trace.plane.normal = best.normal
                work.trace.plane.distance = best.distance
            }
        }
    }

    /// Checks a box's way against a facet's borders, each pushed out by the box.
    ///
    /// - Parameters:
    ///   - facet: The facet.
    ///   - crossing: The facet's entry and exit so far.
    ///   - best: The plane of the latest entry so far.
    ///   - work: The trace.
    /// - Returns: `nil` when the way misses a border; else the index of the last border that set a new entry,
    ///   or -1 (`hitnum`).
    private func traceBorders(
        _ facet: PatchFacet, _ crossing: inout FacetCrossing, _ best: inout FacetPlane, _ work: TraceWork
    ) -> Int? {
        var hitBorder = -1
        for index in facet.borders {
            let number = index - facet.borders.lowerBound
            let border = borders[index]
            let source = planes[border.plane]
            var plane = FacetPlane(normal: source.normal, distance: source.distance)
            if border.isInward {
                // negate each component, as VectorNegate does, so a zero becomes -0 (SIMD's prefix minus
                // subtracts from zero, which keeps +0)
                let normal = source.normal
                plane = FacetPlane(normal: Vector3(-normal.x, -normal.y, -normal.z), distance: -source.distance)
            }
            // NOTE: this works even though the plane might be flipped because the bbox is centered
            let offset = work.offset(source.signBits).dot(plane.normal)
            plane.distance = Float(Double(plane.distance) + Double(abs(offset)))
            guard let hit = crossing.check(plane, work.start, work.end) else { return nil }
            if hit {
                hitBorder = number
                best = plane
            }
        }
        return hitBorder
    }

    /// Sweeps a point through the curve, whose facets have no thickness (`CM_TracePointThroughPatchCollide`).
    ///
    /// - Parameters:
    ///   - work: The trace, a point's.
    ///   - frontFacing: Scratch with a slot for each plane.
    ///   - intersections: Scratch with a slot for each plane.
    func tracePoint(_ work: inout TraceWork, _ frontFacing: inout [Bool], _ intersections: inout [Float]) {
        guard work.curves.clipPoints, work.isPoint else { return }
        // determine the trace's relationship to all planes
        for index in planes.indices {
            let plane = planes[index]
            let (d1, d2) = Self.pointDistances(plane, work)
            frontFacing[index] = d1 > 0
            var intersection = Self.noIntersection
            if d1 != d2 {
                intersection = d1 / (d1 - d2)
                if intersection <= 0 { intersection = Self.noIntersection }
            }
            intersections[index] = intersection
        }
        // see if any of the surface planes are intersected
        for facetIndex in facets.indices where frontFacing[facets[facetIndex].surfacePlane] {
            let facet = facets[facetIndex]
            let intersect = intersections[facet.surfacePlane]
            if intersect < 0 { continue }  // surface is behind the starting point
            if intersect > work.trace.fraction { continue }  // already hit something closer
            if missesBorders(facet, intersect, frontFacing, intersections) { continue }
            // we hit this facet: calculate intersection with a slight pushoff
            let surface = planes[facet.surfacePlane]
            let (d1, d2) = Self.pointDistances(surface, work)
            work.trace.fraction = Float((Double(d1) - ClipBounds.surfaceClipEpsilon) / Double(d1 - d2))
            if work.trace.fraction < 0 { work.trace.fraction = 0 }
            work.trace.plane.normal = surface.normal
            work.trace.plane.distance = surface.distance
        }
    }

    /// Returns a point's start and end distances in front of a plane, pushed by the box's corner.
    ///
    /// - Parameters:
    ///   - plane: The plane.
    ///   - work: The trace.
    /// - Returns: `start · normal − distance + offset` and the same for the end.
    private static func pointDistances(_ plane: Plane, _ work: TraceWork) -> (Float, Float) {
        let offset = work.offset(plane.signBits).dot(plane.normal)
        return (
            work.start.dot(plane.normal) - plane.distance + offset, work.end.dot(plane.normal) - plane.distance + offset
        )
    }

    /// Returns `true` if a box at the trace's start overlaps one of the curve's facets
    /// (`CM_PositionTestInPatchCollide`).
    ///
    /// - Parameters:
    ///   - work: The trace.
    ///   - crossings: Scratch with a slot for each plane (`cross`).
    /// - Returns: `true` if the box is inside the curve.
    func positionTest(_ work: TraceWork, _ crossings: inout [UInt8]) -> Bool {
        // check if it's within the patch bounds
        for axis in 0..<3
        where work.bounds.mins[axis] > bounds.maximum[axis] || work.bounds.maxs[axis] < bounds.minimum[axis] {
            return false
        }
        // check for planes that are crossing
        for index in planes.indices {
            let plane = planes[index]
            let offset = abs(work.offset(plane.signBits).dot(plane.normal))
            let distance = work.start.dot(plane.normal) - plane.distance
            crossings[index] = -offset > distance ? 0 : offset < distance ? 1 : 2
        }
        for facetIndex in facets.indices where crossings[facets[facetIndex].surfacePlane] == 2 {
            let facet = facets[facetIndex]
            var outside = false
            for index in facet.borders {
                let cross = crossings[borders[index].plane]
                if cross != 2 && cross != (borders[index].isInward ? 1 : 0) {
                    outside = true
                    break
                }
            }
            // inside this patch facet
            if !outside { return true }
        }
        return false
    }

    /// Returns `true` if a point's way meets a facet's plane outside one of its borders.
    ///
    /// - Parameters:
    ///   - facet: The facet.
    ///   - intersect: Where the way meets the facet's plane.
    ///   - frontFacing: For each plane, whether the start is in front of it.
    ///   - intersections: For each plane, where the way crosses it.
    /// - Returns: `true` if the hit is outside the facet.
    private func missesBorders(
        _ facet: PatchFacet, _ intersect: Float, _ frontFacing: [Bool], _ intersections: [Float]
    ) -> Bool {
        for index in facet.borders {
            let border = borders[index]
            if frontFacing[border.plane] != border.isInward {
                if intersections[border.plane] > intersect { return true }
            } else if intersections[border.plane] < intersect {
                return true
            }
        }
        return false
    }
}
