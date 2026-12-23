// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_BoxTrace and CM_TransformedBoxTrace (the reference's engine/qcommon/cm_trace.c), run as a stage of
// the design's parallel frame (chunk 4.5); the reference runs every trace serially
public import RadiantBSP
public import RadiantFoundation

/// One trace of a batch: what to sweep, through what, and how the model is placed.
public struct TraceRequest: Equatable, Sendable {
    /// Where the box is at the start.
    public var start: Vector3
    /// Where it would be at the end.
    public var end: Vector3
    /// The box's least corner, relative to the start.
    public var mins: Vector3 = .zero
    /// The box's greatest corner.
    public var maxs: Vector3 = .zero
    /// What to trace against.
    public var model: ClipModelHandle = .world
    /// The contents that stop the trace.
    public var mask: ContentFlags
    /// Whether to sweep an upright capsule as high as the box.
    public var capsule = false
    /// The temporary box, read when ``model`` is ``ClipModelHandle/box``.
    public var box: ClipBox = .initial
    /// Where the model is and how it is turned (origin, then pitch, yaw and roll in degrees), or `nil` to
    /// trace it where it was built.
    public var placement: (origin: Vector3, angles: Vector3)?

    /// Creates a request to sweep a box through the world or a model where it was built.
    ///
    /// - Parameters:
    ///   - start: Where the box is at the start.
    ///   - end: Where it would be at the end.
    ///   - mins: The box's least corner, relative to the start.
    ///   - maxs: The box's greatest corner.
    ///   - model: What to trace against.
    ///   - mask: The contents that stop the trace.
    public init(
        from start: Vector3, to end: Vector3, mins: Vector3 = .zero, maxs: Vector3 = .zero,
        model: ClipModelHandle = .world, mask: ContentFlags
    ) {
        self.start = start
        self.end = end
        self.mins = mins
        self.maxs = maxs
        self.model = model
        self.mask = mask
    }

    /// Returns `true` if two requests ask for the same trace.
    ///
    /// - Parameters:
    ///   - lhs: A request.
    ///   - rhs: Another request.
    /// - Returns: `true` if every part is equal.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.start == rhs.start && lhs.end == rhs.end && lhs.mins == rhs.mins && lhs.maxs == rhs.maxs
            && lhs.model == rhs.model && lhs.mask == rhs.mask && lhs.capsule == rhs.capsule && lhs.box == rhs.box
            && lhs.placement?.origin == rhs.placement?.origin && lhs.placement?.angles == rhs.placement?.angles
    }
}

extension ClipMap {
    /// The traces one task of the stage runs, one after another with one context.
    public static let traceChunkSize = 64

    /// Runs one request with a context.
    ///
    /// - Parameters:
    ///   - request: The trace.
    ///   - context: The caller's scratch.
    /// - Returns: The trace's result.
    /// - Throws: ``EngineError/drop(_:)`` when the request names no model.
    public func trace(_ request: TraceRequest, context: inout TraceContext) throws(EngineError) -> Trace {
        guard let placement = request.placement else {
            return try trace(
                from: request.start, to: request.end, mins: request.mins, maxs: request.maxs, model: request.model,
                mask: request.mask, capsule: request.capsule, box: request.box, context: &context)
        }
        return try transformedTrace(
            from: request.start, to: request.end, mins: request.mins, maxs: request.maxs, model: request.model,
            mask: request.mask, origin: placement.origin, angles: placement.angles, capsule: request.capsule,
            box: request.box, context: &context)
    }

    /// Runs a batch of traces, at once or one after another, and returns their results in the requests' order
    /// (design chunk 4.5).
    ///
    /// The batch is cut into runs of ``traceChunkSize`` by ``ParallelStage/ranges(count:size:)``; each run gets its
    /// own ``TraceContext``, and each trace's result depends only on its request, so `com_parallel 0` and `1`
    /// give the same results bit for bit.
    ///
    /// ```swift
    /// let results = try clip.traces(requests, isParallel: cvars.parallel)
    /// ```
    ///
    /// - Parameters:
    ///   - requests: The traces.
    ///   - curves: Which curves stop the traces.
    ///   - isParallel: Whether to run the runs at once (`com_parallel 1`) or one after another.
    /// - Returns: One result for each request.
    /// - Throws: ``EngineError/drop(_:)`` for the first request, in order, that names no model.
    public func traces(
        _ requests: [TraceRequest], curves: TraceCurves = .standard, isParallel: Bool
    ) throws(EngineError) -> [Trace] {
        let ranges = ParallelStage.ranges(count: requests.count, size: Self.traceChunkSize)
        let runs = ParallelStage.mapNow(ranges, isParallel: isParallel) { range in
            var context = TraceContext(map: self)
            context.curves = curves
            return Result { () throws(EngineError) -> [Trace] in
                try requests[range].map { request throws(EngineError) in try self.trace(request, context: &context) }
            }
        }
        var results: [Trace] = []
        results.reserveCapacity(requests.count)
        for run in runs { results += try run.get() }
        return results
    }
}
