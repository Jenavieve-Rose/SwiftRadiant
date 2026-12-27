// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SetFacetFilter, TraceAgainstFacet, SphereCull, TraceAgainstSurface and TraceLine,
// id's q3map/light_trace.c
import RadiantFoundation

/// The result of tracing a segment (`trace_t`).
struct LightTrace: Sendable {
    /// The fraction of light that gets through translucent surfaces, per channel; 1 when nothing filters it.
    var filter = Vector3(1, 1, 1)

    /// The point where an opaque surface was hit, or the end.
    var hit = Vector3.zero

    /// The fraction of the segment before the first opaque surface; 1 when none was hit.
    var hitFraction: Float = 1

    /// Whether the segment entered solid or hit an opaque surface.
    var passSolid = false
}

/// Per-worker scratch space for traces, so a trace allocates nothing (`traceWork_t`).
///
/// Each worker owns one; nothing in it is shared.
struct LightTraceScratch: Sendable {
    /// The trace number at which each surface was last tested, in place of id's cleared bit set.
    var stamps: [UInt32]

    /// The number of the current trace.
    var stamp: UInt32 = 0

    /// The open leaves the current trace crosses.
    var openLeaves: [Int] = []

    /// What stops the work.
    ///
    /// A surface can have so many samples that asking between surfaces isn't enough.
    let monitor: WorkMonitor

    /// Creates scratch space for a map.
    ///
    /// - Parameters:
    ///   - surfaceCount: The number of drawn surfaces.
    ///   - monitor: What stops the work.
    init(surfaceCount: Int, monitor: WorkMonitor = WorkMonitor()) {
        self.monitor = monitor
        stamps = Array(repeating: 0, count: surfaceCount)
        openLeaves.reserveCapacity(256)
    }
}

/// Traces segments through the world for shadows: first through the BSP tree's solid leaves, then against
/// the surfaces in the open leaves crossed.
struct LightTracer: Sendable {
    /// The BSP tree.
    let tree: LightTraceTree

    /// The shadow-casting form of each surface, or `nil` for surfaces light passes through.
    let surfaceTests: [LightSurfaceTest?]

    /// The surfaces in each leaf, as ranges of `leafSurfaces`.
    let leafRanges: [Range<Int>]

    /// The surface indexes leaves refer to.
    let leafSurfaces: [Int]

    /// Whether curved patches cast shadows (`patchshadows`).
    let patchShadows: Bool

    /// Whether a translucent-shadow surface without an image blocks light
    /// (``LightOptions/fixAlphaShadowWithoutImage``).
    var fixAlphaShadowWithoutImage = false

    /// Whether a trace keeps the point where it entered solid when no surface is hit first
    /// (``LightOptions/keepSolidHitPoint``).
    var keepSolidHitPoint = false

    /// How far past a facet's edge a hit still counts (`ON_EPSILON`).
    static let onEpsilon = 0.1

    /// Traces a segment (`TraceLine`).
    ///
    /// - Parameters:
    ///   - start: The start, usually the lit point.
    ///   - stop: The end, usually the light.
    ///   - testAll: Whether to test surfaces even after solid is entered, to find the exact first hit.
    ///   - scratch: The worker's scratch space.
    /// - Returns: The trace.
    func trace(_ start: Vector3, _ stop: Vector3, testAll: Bool, scratch: inout LightTraceScratch) -> LightTrace {
        var result = LightTrace()
        scratch.openLeaves.removeAll(keepingCapacity: true)
        let solid = tree.trace(tree.root, start, stop, openLeaves: &scratch.openLeaves)
        if let solid {
            result.hit = solid
            result.passSolid = true
            if !testAll { return result }
        }
        scratch.stamp &+= 1
        if scratch.stamp == 0 {
            for index in scratch.stamps.indices { scratch.stamps[index] = 0 }
            scratch.stamp = 1
        }
        let oldHitFraction = result.hitFraction
        for leaf in scratch.openLeaves {
            for slot in leafRanges[leaf] {
                let surface = leafSurfaces[slot]
                if scratch.stamps[surface] == scratch.stamp { continue }
                scratch.stamps[surface] = scratch.stamp
                guard let test = surfaceTests[surface] else { continue }
                if !patchShadows && test.isPatch { continue }
                traceAgainst(test, start, stop, &result)
            }
            if result.hitFraction < oldHitFraction {
                result.passSolid = true
                break
            }
        }
        if keepSolidHitPoint, let solid, result.hitFraction == oldHitFraction {
            let length = LightMath.length(stop - start)
            result.hit = solid
            result.hitFraction = length > 0 ? LightMath.length(solid - start) / length : 0
            return result
        }
        result.hit = LightMath.between(start, stop, Double(result.hitFraction))
        return result
    }

    /// Tests a segment against a surface's facets unless its bounding sphere is clear of the segment
    /// (`TraceAgainstSurface`, `SphereCull`).
    ///
    /// - Parameters:
    ///   - test: The surface.
    ///   - start: The segment's start.
    ///   - stop: The segment's end.
    ///   - result: The trace, updated.
    private func traceAgainst(_ test: LightSurfaceTest, _ start: Vector3, _ stop: Vector3, _ result: inout LightTrace) {
        var direction = stop - start
        let length = LightMath.normalize(&direction)
        let along = Double(Float(GeometryMath.wideDot(test.origin - start, direction)))
        let radius = Double(test.radius)
        if along > Double(length) + radius || along < -radius { return }
        let on = GeometryMath.multiplyAdd(start, along, direction)
        if Double(Float(LightMath.wideLength(on - test.origin))) > radius { return }
        for facet in test.facets {
            traceAgainst(facet, of: test, start, stop, &result)
        }
    }

    /// Tests a segment against one facet (`TraceAgainstFacet`).
    ///
    /// An end within a unit of the facet's plane is the facet's own surface and doesn't hit it.
    ///
    /// - Parameters:
    ///   - facet: The facet.
    ///   - test: The facet's surface.
    ///   - start: The segment's start.
    ///   - stop: The segment's end.
    ///   - result: The trace, updated.
    private func traceAgainst(
        _ facet: LightFacet, of test: LightSurfaceTest, _ start: Vector3, _ stop: Vector3,
        _ result: inout LightTrace
    ) {
        let normal = Vector3(facet.surface.x, facet.surface.y, facet.surface.z)
        let distance = Double(facet.surface.w)
        let d1 = Double(Float(GeometryMath.wideDot(start, normal) - distance))
        if d1 > -1 && d1 < 1 { return }
        let d2 = Double(Float(GeometryMath.wideDot(stop, normal) - distance))
        if d2 > -1 && d2 < 1 { return }
        let fraction = Double(Float((d1 - Self.onEpsilon) / (d1 - d2)))
        if fraction <= 0 || fraction >= Double(result.hitFraction) { return }
        let point = LightMath.between(start, stop, fraction)
        for boundary in facet.boundaries
        where GeometryMath.wideDot(point, Vector3(boundary.x, boundary.y, boundary.z))
            > Double(boundary.w) + Self.onEpsilon
        {
            return
        }
        if test.alphaShadow {
            filter(&result, test, facet, point)
        } else {
            result.filter = .zero
            result.hitFraction = Float(fraction)
        }
    }

    /// Dims the trace's filter where it crosses an opaque texel of a translucent shadow (`SetFacetFilter`).
    ///
    /// Without an image, id's code clears a copy of the point instead of the filter, so light passes; with
    /// ``fixAlphaShadowWithoutImage`` the filter is cleared, as id's comment intends.
    ///
    /// - Parameters:
    ///   - result: The trace, updated.
    ///   - test: The surface.
    ///   - facet: The facet hit.
    ///   - point: The point hit.
    private func filter(_ result: inout LightTrace, _ test: LightSurfaceTest, _ facet: LightFacet, _ point: Vector3) {
        guard let image = test.image, image.width > 0, image.height > 0 else {
            if fixAlphaShadowWithoutImage { result.filter = .zero }
            return
        }
        let matrix = facet.textureMatrix
        var s = point.dot(Vector3(matrix.0.x, matrix.0.y, matrix.0.z)) + matrix.0.w
        var t = point.dot(Vector3(matrix.1.x, matrix.1.y, matrix.1.z)) + matrix.1.w
        s -= s.rounded(.down)
        t -= t.rounded(.down)
        let column = min(Int(s * Float(image.width)), image.width - 1)
        let row = min(Int(t * Float(image.height)), image.height - 1)
        let alpha: Float = image.alpha[row * image.width + column] < 128 ? 0 : 255
        result.filter = result.filter * (255 - alpha) / 255
    }
}
