// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_BoxSightTrace, CM_TransformedBoxSightTrace, CM_SightTraceThroughTree, CM_SightTraceToLeaf and
// CM_SightTraceThroughPatch, the reference's engine/qcommon/cm_trace.c
public import RadiantBSP
public import RadiantFoundation

extension ClipMap {
    /// Returns `true` if a box can be swept from one point to another without meeting anything
    /// (`CM_BoxSightTrace`).
    ///
    /// It stops at the first thing in the way rather than finding the nearest. When the start and end are the
    /// same, it tests whether the start is clear.
    ///
    /// - Parameters:
    ///   - start: Where the box is at the start.
    ///   - end: Where it would be at the end.
    ///   - mins: The box's least corner, relative to the start.
    ///   - maxs: The box's greatest corner.
    ///   - model: What to trace against; the world by default.
    ///   - mask: The contents that block the sight.
    ///   - capsule: Whether to sweep an upright capsule as high as the box (`cylinder`).
    ///   - box: The temporary box, read when `model` is ``ClipModelHandle/box``.
    ///   - context: The caller's scratch, sized for this map.
    /// - Returns: `true` if nothing is in the way.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    public func sightTrace(
        from start: Vector3, to end: Vector3, mins: Vector3 = .zero, maxs: Vector3 = .zero,
        model: ClipModelHandle = .world, mask: ContentFlags, capsule: Bool = false, box: ClipBox = .initial,
        context: inout TraceContext
    ) throws(EngineError) -> Bool {
        let sweep = Sweep(start: start, end: end, mins: mins, maxs: maxs, model: model, mask: mask, box: box)
        return try sightTrace(sweep, capsule: capsule, sphere: .none, context: &context)
    }

    /// Returns `true` if a box can be swept through a model that is moved and turned without meeting anything
    /// (`CM_TransformedBoxSightTrace`).
    ///
    /// - Parameters:
    ///   - start: Where the box is at the start, in the world.
    ///   - end: Where it would be at the end.
    ///   - mins: The box's least corner, relative to the start.
    ///   - maxs: The box's greatest corner.
    ///   - model: What to trace against.
    ///   - mask: The contents that block the sight.
    ///   - origin: Where the model is.
    ///   - angles: The model's pitch, yaw and roll in degrees.
    ///   - capsule: Whether to sweep an upright capsule as high as the box (`cylinder`).
    ///   - box: The temporary box, read when `model` is ``ClipModelHandle/box``.
    ///   - context: The caller's scratch, sized for this map.
    /// - Returns: `true` if nothing is in the way.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    public func transformedSightTrace(
        from start: Vector3, to end: Vector3, mins: Vector3 = .zero, maxs: Vector3 = .zero, model: ClipModelHandle,
        mask: ContentFlags, origin: Vector3, angles: Vector3, capsule: Bool = false, box: ClipBox = .initial,
        context: inout TraceContext
    ) throws(EngineError) -> Bool {
        let local = LocalSweep(start: start, end: end, mins: mins, maxs: maxs, origin: origin, angles: angles)
        return try sightTrace(
            local.sweep(model: model, mask: mask, box: box), capsule: capsule, sphere: local.sphere(capsule: capsule),
            context: &context)
    }

    /// Sweeps a box until something is in the way (`CM_BoxSightTrace`).
    ///
    /// - Parameters:
    ///   - sweep: What to sweep, and through what.
    ///   - capsule: Whether to sweep a capsule.
    ///   - sphere: The capsule already set up, or ``TraceSphere/none``.
    ///   - context: The caller's scratch.
    /// - Returns: `true` if nothing is in the way.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    func sightTrace(
        _ sweep: Sweep, capsule: Bool, sphere: TraceSphere, context: inout TraceContext
    ) throws(EngineError) -> Bool {
        let leaf = try self.model(sweep.model).leaf
        context.prepare(for: self)
        // for multi-check avoidance
        context.marks.beginQuery()
        var work = TraceWork(sweep, capsule: capsule, sphere: sphere, curves: context.curves)
        // check for position test special case
        if sweep.start == sweep.end {
            if sweep.model != .world { testInLeaf(leaf, &work, &context) } else { positionTest(&work, &context) }
            return !work.trace.startSolid
        }
        // check for point special case
        work.setExtents()
        // general sweeping through world
        if sweep.model != .world { return sightTraceToLeaf(leaf, &work, &context) }
        return sightTraceThroughTree(0, fractions: (0, 1), work.start, work.end, &work, &context)
    }

    /// Walks the sight trace through the leafs the way touches, until one blocks it (`CM_SightTraceThroughTree`).
    ///
    /// - Parameters:
    ///   - number: The node, or the leaf `-(number + 1)`.
    ///   - fractions: The stretch's start and end as parts of the whole way.
    ///   - p1: The stretch's start.
    ///   - p2: The stretch's end.
    ///   - work: The trace.
    ///   - context: The caller's scratch.
    /// - Returns: `true` if nothing in the leafs reached blocks the way.
    func sightTraceThroughTree(
        _ number: Int, fractions: (Float, Float), _ p1: Vector3, _ p2: Vector3, _ work: inout TraceWork,
        _ context: inout TraceContext
    ) -> Bool {
        // if < 0, we are in a leaf node
        guard number >= 0 else { return sightTraceToLeaf(leafs[-1 - number], &work, &context) }
        let node = nodes[number]
        let (t1, t2, offset) = Self.nodeDistances(planes[node.plane], p1, p2, work)
        // see which sides we need to consider
        if t1 >= offset + 1, t2 >= offset + 1 {
            return sightTraceThroughTree(node.front, fractions: fractions, p1, p2, &work, &context)
        }
        if t1 < -offset - 1, t2 < -offset - 1 {
            return sightTraceThroughTree(node.back, fractions: fractions, p1, p2, &work, &context)
        }
        let split = NodeSplit(t1: t1, t2: t2, offset: offset)
        let (p1f, p2f) = fractions
        let (first, second) = split.side == 0 ? (node.front, node.back) : (node.back, node.front)
        let nearFraction = p1f + (p2f - p1f) * split.near
        let near = NodeSplit.point(p1, p2, split.near)
        guard sightTraceThroughTree(first, fractions: (p1f, nearFraction), p1, near, &work, &context) else {
            return false
        }
        let farFraction = p1f + (p2f - p1f) * split.far
        let far = NodeSplit.point(p1, p2, split.far)
        return sightTraceThroughTree(second, fractions: (farFraction, p2f), far, p2, &work, &context)
    }

    /// Returns `true` if no brush or curve of a leaf blocks the way (`CM_SightTraceToLeaf`).
    ///
    /// - Parameters:
    ///   - leaf: The leaf, or a model's.
    ///   - work: The trace.
    ///   - context: The caller's scratch.
    /// - Returns: `true` if the way is clear in the leaf.
    func sightTraceToLeaf(_ leaf: ClipLeaf, _ work: inout TraceWork, _ context: inout TraceContext) -> Bool {
        // test box position against all brushes in the leaf
        for entry in leaf.leafBrushRange {
            let index = leafBrushes[entry]
            // already checked this brush in another leaf
            guard context.marks.visitBrush(index) else { continue }
            let brush = traceBrush(index, box: work.box)
            if brush.contents.isDisjoint(with: work.contents) { continue }
            if !sightTraceThroughBrush(brush, work) { return false }
        }
        // test against all patches
        guard work.curves.collide else { return true }
        for entry in leaf.leafSurfaceRange {
            let patch = surfacePatches[leafSurfaces[entry]]
            guard patch >= 0, context.marks.visitPatch(patch) else { continue }
            if patchSources[patch].contents.isDisjoint(with: work.contents) { continue }
            // CM_SightTraceThroughPatch
            patchCollides[patch].trace(&work, &context)
            if work.trace.allSolid || work.trace.startSolid || work.trace.fraction < 1 { return false }
        }
        return true
    }
}
