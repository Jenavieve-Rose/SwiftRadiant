// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_TraceThroughTree, CM_TraceToLeaf and CM_TraceThroughPatch, the reference's
// engine/qcommon/cm_trace.c
import RadiantFoundation

/// Where a trace's way crosses a node's plane, with the box's reach on either side (the middle of
/// `CM_TraceThroughTree` and `CM_SightTraceThroughTree`).
struct NodeSplit {
    /// The child the start is on: 0 in front, 1 behind (`side`).
    let side: Int
    /// The part of the way to just before the plane, from 0 to 1 (`frac`).
    let near: Float
    /// The part of the way to just past it (`frac2`).
    let far: Float

    /// Works out the split, the crosspoints put `SURFACE_CLIP_EPSILON` on the near side.
    ///
    /// `1.0 / (t1 - t2)` and the epsilon are `double` in the C, so those steps are worked out in double
    /// precision and rounded as the C stores them.
    ///
    /// - Parameters:
    ///   - t1: The start's distance in front of the plane.
    ///   - t2: The end's distance.
    ///   - offset: The box's reach across the plane.
    init(t1: Float, t2: Float, offset: Float) {
        let epsilon = ClipBounds.surfaceClipEpsilon
        var near: Float
        var far: Float
        if t1 < t2 {
            let inverse = Double(Float(1.0 / Double(t1 - t2)))
            side = 1
            far = Float((Double(t1 + offset) + epsilon) * inverse)
            near = Float((Double(t1 - offset) + epsilon) * inverse)
        } else if t1 > t2 {
            let inverse = Double(Float(1.0 / Double(t1 - t2)))
            side = 0
            far = Float((Double(t1 - offset) - epsilon) * inverse)
            near = Float((Double(t1 + offset) + epsilon) * inverse)
        } else {
            side = 0
            near = 1
            far = 0
        }
        // move up to the node, and go past it
        if near < 0 { near = 0 }
        if near > 1 { near = 1 }
        if far < 0 { far = 0 }
        if far > 1 { far = 1 }
        self.near = near
        self.far = far
    }

    /// Returns the point a part of the way along a segment (`p1 + frac * (p2 - p1)`).
    ///
    /// - Parameters:
    ///   - p1: The segment's start.
    ///   - p2: Its end.
    ///   - fraction: The part of the way.
    /// - Returns: The point.
    static func point(_ p1: Vector3, _ p2: Vector3, _ fraction: Float) -> Vector3 {
        p1 + fraction * (p2 - p1)
    }
}

extension ClipMap {
    /// Returns a node's plane distances for a stretch of the way, and how far the box reaches across it.
    ///
    /// - Parameters:
    ///   - plane: The node's plane.
    ///   - p1: The stretch's start.
    ///   - p2: Its end.
    ///   - work: The trace.
    /// - Returns: The two distances in front of the plane (`t1`, `t2`) and the reach (`offset`).
    static func nodeDistances(
        _ plane: ClipPlane, _ p1: Vector3, _ p2: Vector3, _ work: TraceWork
    ) -> (t1: Float, t2: Float, offset: Float) {
        // adjust the plane distance apropriately for mins/maxs
        if plane.type < 3 {
            let axis = Int(plane.type)
            return (p1[axis] - plane.distance, p2[axis] - plane.distance, work.extents[axis])
        }
        // a box's reach across a slanted plane is taken as 2048 ("this is silly")
        return (plane.normal.dot(p1) - plane.distance, plane.normal.dot(p2) - plane.distance, work.isPoint ? 0 : 2048)
    }

    /// Walks the trace through every leaf the way touches from a node, nearest first (`CM_TraceThroughTree`).
    ///
    /// For a point the leafs come exactly in order; a box can hit something in a later leaf at a smaller
    /// fraction, so every leaf it touches is still tested.
    ///
    /// - Parameters:
    ///   - number: The node, or the leaf `-(number + 1)`.
    ///   - fractions: The stretch's start and end as parts of the whole way (`p1f`, `p2f`).
    ///   - p1: The stretch's start.
    ///   - p2: The stretch's end.
    ///   - work: The trace.
    ///   - context: The caller's scratch.
    func traceThroughTree(
        _ number: Int, fractions: (Float, Float), _ p1: Vector3, _ p2: Vector3, _ work: inout TraceWork,
        _ context: inout TraceContext
    ) {
        if work.trace.fraction <= fractions.0 { return }  // already hit something nearer
        // if < 0, we are in a leaf node
        guard number >= 0 else {
            traceToLeaf(leafs[-1 - number], &work, &context)
            return
        }
        let node = nodes[number]
        let (t1, t2, offset) = Self.nodeDistances(planes[node.plane], p1, p2, work)
        // see which sides we need to consider
        if t1 >= offset + 1, t2 >= offset + 1 {
            traceThroughTree(node.front, fractions: fractions, p1, p2, &work, &context)
            return
        }
        if t1 < -offset - 1, t2 < -offset - 1 {
            traceThroughTree(node.back, fractions: fractions, p1, p2, &work, &context)
            return
        }
        let split = NodeSplit(t1: t1, t2: t2, offset: offset)
        let (p1f, p2f) = fractions
        let nearFraction = p1f + (p2f - p1f) * split.near
        let near = NodeSplit.point(p1, p2, split.near)
        traceThroughTree(
            split.side == 0 ? node.front : node.back, fractions: (p1f, nearFraction), p1, near, &work, &context)
        let farFraction = p1f + (p2f - p1f) * split.far
        let far = NodeSplit.point(p1, p2, split.far)
        traceThroughTree(
            split.side == 0 ? node.back : node.front, fractions: (farFraction, p2f), far, p2, &work, &context)
    }

    /// Sweeps the trace through every brush and curve of a leaf not yet tested (`CM_TraceToLeaf`).
    ///
    /// - Parameters:
    ///   - leaf: The leaf, or a model's.
    ///   - work: The trace.
    ///   - context: The caller's scratch.
    func traceToLeaf(_ leaf: ClipLeaf, _ work: inout TraceWork, _ context: inout TraceContext) {
        // test box position against all brushes in the leaf
        for entry in leaf.leafBrushRange {
            let index = leafBrushes[entry]
            // already checked this brush in another leaf
            guard context.marks.visitBrush(index) else { continue }
            let brush = traceBrush(index, box: work.box)
            if brush.contents.isDisjoint(with: work.contents) { continue }
            traceThroughBrush(brush, &work)
            if work.trace.fraction == 0 { return }
        }
        // test against all patches
        guard work.curves.collide else { return }
        for entry in leaf.leafSurfaceRange {
            let patch = surfacePatches[leafSurfaces[entry]]
            guard patch >= 0, context.marks.visitPatch(patch) else { continue }
            let source = patchSources[patch]
            if source.contents.isDisjoint(with: work.contents) { continue }
            // CM_TraceThroughPatch
            let oldFraction = work.trace.fraction
            patchCollides[patch].trace(&work, &context)
            if work.trace.fraction < oldFraction {
                work.trace.surfaceFlags = source.surfaceFlags
                work.trace.contents = source.contents
            }
            if work.trace.fraction == 0 { return }
        }
    }
}
