// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_BoxTrace and CM_TransformedBoxTrace, the reference's engine/qcommon/cm_trace.c; AngleVectorsLeft
// (engine/qcommon/q_math.c)
public import RadiantBSP
public import RadiantFoundation

extension ClipMap {
    /// Sweeps a box from one point to another through the world or a model, and returns what stopped it
    /// (`CM_BoxTrace`).
    ///
    /// A box with no size is a point. When the start and end are the same, the trace only tests whether the
    /// box is in something already. The box is first made symmetric about its centre.
    ///
    /// ```swift
    /// var context = TraceContext(map: clip)
    /// let trace = try clip.trace(from: start, to: end, mins: Vector3(-16, -16, 0), maxs: Vector3(16, 16, 72),
    ///                            mask: [.solid, .playerClip], context: &context)
    /// ```
    ///
    /// - Parameters:
    ///   - start: Where the box is at the start.
    ///   - end: Where it would be at the end if nothing were in the way.
    ///   - mins: The box's least corner, relative to the start.
    ///   - maxs: The box's greatest corner.
    ///   - model: What to trace against; the world by default.
    ///   - mask: The contents that stop the trace.
    ///   - capsule: Whether to sweep an upright capsule as high as the box (`cylinder`).
    ///   - box: The temporary box, read when `model` is ``ClipModelHandle/box``.
    ///   - context: The caller's scratch, sized for this map.
    /// - Returns: The trace's result.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    public func trace(
        from start: Vector3, to end: Vector3, mins: Vector3 = .zero, maxs: Vector3 = .zero,
        model: ClipModelHandle = .world, mask: ContentFlags, capsule: Bool = false, box: ClipBox = .initial,
        context: inout TraceContext
    ) throws(EngineError) -> Trace {
        let sweep = Sweep(start: start, end: end, mins: mins, maxs: maxs, model: model, mask: mask, box: box)
        return try trace(sweep, capsule: capsule, sphere: .none, context: &context)
    }

    /// Sweeps a box (`CM_BoxTrace`), with the capsule `CM_TransformedBoxTrace` may have set up.
    ///
    /// - Parameters:
    ///   - sweep: What to sweep, and through what.
    ///   - capsule: Whether to sweep a capsule.
    ///   - sphere: The capsule already set up, or ``TraceSphere/none``.
    ///   - context: The caller's scratch.
    /// - Returns: The trace's result.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    func trace(
        _ sweep: Sweep, capsule: Bool, sphere: TraceSphere, context: inout TraceContext
    ) throws(EngineError) -> Trace {
        let (start, end, model) = (sweep.start, sweep.end, sweep.model)
        let leaf = try self.model(model).leaf
        context.prepare(for: self)
        // for multi-check avoidance
        context.marks.beginQuery()
        // fill in a default trace
        var work = TraceWork(sweep, capsule: capsule, sphere: sphere, curves: context.curves)
        // check for position test special case
        if start == end {
            if model != .world { testInLeaf(leaf, &work, &context) } else { positionTest(&work, &context) }
        } else {
            // check for point special case
            work.setExtents()
            // general sweeping through world
            if model != .world {
                traceToLeaf(leaf, &work, &context)
            } else {
                traceThroughTree(0, fractions: (0, 1), work.start, work.end, &work, &context)
            }
        }
        // generate endpos from the original, unmodified start/end
        work.trace.endPosition = work.trace.fraction == 1 ? end : start + work.trace.fraction * (end - start)
        return work.trace
    }

    /// Sweeps a box through a model that is moved and turned, and returns what stopped it, with the plane
    /// turned back into the world (`CM_TransformedBoxTrace`).
    ///
    /// The plane's distance stays the one in the model's frame, as the reference leaves it.
    ///
    /// - Parameters:
    ///   - start: Where the box is at the start, in the world.
    ///   - end: Where it would be at the end.
    ///   - mins: The box's least corner, relative to the start.
    ///   - maxs: The box's greatest corner.
    ///   - model: What to trace against.
    ///   - mask: The contents that stop the trace.
    ///   - origin: Where the model is.
    ///   - angles: The model's pitch, yaw and roll in degrees.
    ///   - capsule: Whether to sweep an upright capsule as high as the box (`cylinder`).
    ///   - box: The temporary box, read when `model` is ``ClipModelHandle/box``.
    ///   - context: The caller's scratch, sized for this map.
    /// - Returns: The trace's result.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    public func transformedTrace(
        from start: Vector3, to end: Vector3, mins: Vector3 = .zero, maxs: Vector3 = .zero, model: ClipModelHandle,
        mask: ContentFlags, origin: Vector3, angles: Vector3, capsule: Bool = false, box: ClipBox = .initial,
        context: inout TraceContext
    ) throws(EngineError) -> Trace {
        let local = LocalSweep(start: start, end: end, mins: mins, maxs: maxs, origin: origin, angles: angles)
        // sweep the box through the model
        var trace = try self.trace(
            local.sweep(model: model, mask: mask, box: box), capsule: capsule, sphere: local.sphere(capsule: capsule),
            context: &context)
        // if the bmodel was rotated and there was a collision, rotate the collision plane back
        if local.isRotated, trace.fraction != 1 {
            // VectorNegate, which makes a zero angle -0
            let (forward, left, up) = RitualMath.angleVectors(Vector3(-angles.x, -angles.y, -angles.z))
            let normal = trace.plane.normal
            trace.plane.normal = Vector3(normal.dot(forward), normal.dot(left), normal.dot(up))
        }
        // re-calculate the end position of the trace because the trace.endpos calculated by CM_Trace could be
        // rotated and have an offset
        trace.endPosition = start + trace.fraction * (end - start)
        return trace
    }
}

/// What one trace sweeps, and through what: the parameters `CM_BoxTrace` and `CM_BoxSightTrace` share.
struct Sweep {
    /// Where the box is at the start.
    var start: Vector3
    /// Where it would be at the end.
    var end: Vector3
    /// The box's least corner, relative to the start.
    var mins: Vector3
    /// The box's greatest corner.
    var maxs: Vector3
    /// What to trace against.
    var model: ClipModelHandle
    /// The contents that stop the trace.
    var mask: ContentFlags
    /// The temporary box.
    var box: ClipBox
}

/// A sweep moved into a model's own frame: the set-up half of `CM_TransformedBoxTrace` and
/// `CM_TransformedBoxSightTrace`.
struct LocalSweep {
    /// The box's centre at the start, in the model's frame (`start_l`).
    var start: Vector3
    /// The box's centre at the end (`end_l`).
    var end: Vector3
    /// The box's least corner about its centre (`symetricSize[0]`).
    var mins: Vector3
    /// The box's greatest corner (`symetricSize[1]`).
    var maxs: Vector3
    /// A Boolean value that indicates whether the model is turned.
    var isRotated: Bool
    /// The model's forward, left and up, when it is turned.
    var axes: (forward: Vector3, left: Vector3, up: Vector3)

    /// Moves a sweep into a model's frame.
    ///
    /// - Parameters:
    ///   - start: Where the box is at the start, in the world.
    ///   - end: Where it would be at the end.
    ///   - mins: The box's least corner, relative to the start.
    ///   - maxs: The box's greatest corner.
    ///   - origin: Where the model is.
    ///   - angles: The model's pitch, yaw and roll in degrees.
    init(start: Vector3, end: Vector3, mins: Vector3, maxs: Vector3, origin: Vector3, angles: Vector3) {
        // adjust so that mins and maxs are always symetric
        let offset = (mins + maxs) * 0.5
        self.mins = mins - offset
        self.maxs = maxs - offset
        // subtract origin offset
        self.start = (start + offset) - origin
        self.end = (end + offset) - origin
        isRotated = angles.x != 0 || angles.y != 0 || angles.z != 0
        axes = (.zero, .zero, .zero)
        guard isRotated else { return }
        // rotate start and end into the models frame of reference
        axes = RitualMath.angleVectors(angles)
        self.start = Self.rotate(self.start, axes)
        self.end = Self.rotate(self.end, axes)
    }

    /// Returns the sweep in the model's frame.
    ///
    /// - Parameters:
    ///   - model: What to trace against.
    ///   - mask: The contents that stop the trace.
    ///   - box: The temporary box.
    /// - Returns: The sweep.
    func sweep(model: ClipModelHandle, mask: ContentFlags, box: ClipBox) -> Sweep {
        Sweep(start: start, end: end, mins: mins, maxs: maxs, model: model, mask: mask, box: box)
    }

    /// Returns a vector in the model's frame.
    ///
    /// - Parameters:
    ///   - vector: The vector in the world's frame.
    ///   - axes: The model's forward, left and up.
    /// - Returns: Its dot products with each.
    static func rotate(_ vector: Vector3, _ axes: (forward: Vector3, left: Vector3, up: Vector3)) -> Vector3 {
        Vector3(vector.dot(axes.forward), vector.dot(axes.left), vector.dot(axes.up))
    }

    /// Returns the capsule the sweep would use, with its offset turned into the model's frame.
    ///
    /// - Parameter capsule: Whether to sweep a capsule (`sphere.use = cylinder`).
    /// - Returns: The capsule.
    func sphere(capsule: Bool) -> TraceSphere {
        let halfWidth = maxs.x
        let halfHeight = maxs.z
        let radius = halfWidth > halfHeight ? halfHeight : halfWidth
        let reach = halfHeight - radius
        let offset =
            isRotated
            ? Vector3(axes.forward.z * reach, axes.left.z * reach, axes.up.z * reach) : Vector3(0, 0, reach)
        return TraceSphere(use: capsule, radius: radius, offset: offset)
    }
}
