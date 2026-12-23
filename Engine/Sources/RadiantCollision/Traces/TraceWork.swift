// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: traceWork_t and sphere_t (the reference's engine/qcommon/cm_local.h); the set-up half of CM_BoxTrace
// and CM_BoxSightTrace (cm_trace.c)
import RadiantBSP
import RadiantFoundation

/// The capsule a trace sweeps instead of its box (`sphere_t`).
///
/// The reference keeps one in a global that `CM_TransformedBoxTrace` sets before calling `CM_BoxTrace` and that
/// `CM_BoxTrace` clears when it returns; here it travels with the trace.
struct TraceSphere {
    /// A Boolean value that indicates whether the trace is a capsule's (`use`).
    var use = false
    /// The radius of the capsule's two spheres (`radius`).
    var radius: Float = 0
    /// From the capsule's middle to the centre of its top sphere (`offset`).
    var offset: Vector3 = .zero

    /// No capsule.
    static let none = TraceSphere()
}

/// One trace's state while it runs (`traceWork_t`).
///
/// It lives on the stack of the call that runs the trace. The reference's `height`, `radius` and `maxOffset`
/// are set but never read, and are left out; `offsets[8]` is worked out from ``size`` by ``offset(_:)``.
struct TraceWork {
    /// The box's centre at the start (`start`).
    var start: Vector3
    /// The box's centre at the end (`end`).
    var end: Vector3
    /// The box's corners about its centre: `size[0]` and `size[1]`.
    var size: (mins: Vector3, maxs: Vector3)
    /// The box's half sizes, or zero for a point (`extents`).
    var extents: Vector3 = .zero
    /// The box round the whole way (`bounds`).
    var bounds: (mins: Vector3, maxs: Vector3)
    /// The contents that stop the trace (`contents`).
    var contents: ContentFlags
    /// A Boolean value that indicates whether the box has no size (`isPoint`).
    var isPoint = false
    /// The capsule swept instead of the box, if any.
    var sphere: TraceSphere
    /// The temporary box, used when the trace meets the box hull's brush.
    var box: ClipBox
    /// Which curves stop the trace.
    var curves: TraceCurves
    /// The result so far (`trace`).
    var trace = Trace()

    /// Sets up a trace as `CM_BoxTrace` does: the box made symmetric about its centre, and the way's bounds.
    ///
    /// - Parameters:
    ///   - sweep: What to sweep, and through what.
    ///   - capsule: Whether to sweep a capsule (`cylinder`); ignored when `sphere` is already in use.
    ///   - sphere: The capsule `CM_TransformedBoxTrace` set up, or ``TraceSphere/none``.
    ///   - curves: Which curves stop the trace.
    init(_ sweep: Sweep, capsule: Bool, sphere: TraceSphere, curves: TraceCurves) {
        let (mins, maxs) = (sweep.mins, sweep.maxs)
        // adjust so that mins and maxs are always symetric, which avoids some complications with plane
        // expanding of rotated bmodels
        let offset = (mins + maxs) * 0.5
        size = (mins - offset, maxs - offset)
        start = sweep.start + offset
        end = sweep.end + offset
        contents = sweep.mask
        self.sphere = sphere
        box = sweep.box
        self.curves = curves
        if capsule, !sphere.use {
            let radius = size.maxs.x > size.maxs.z ? size.maxs.z : size.maxs.x
            self.sphere = TraceSphere(use: true, radius: radius, offset: Vector3(0, 0, size.maxs.z - radius))
        }
        bounds = (.zero, .zero)
        for axis in 0..<3 {
            let (low, high) = start[axis] < end[axis] ? (start, end) : (end, start)
            bounds.mins[axis] = low[axis] + size.mins[axis]
            bounds.maxs[axis] = high[axis] + size.maxs[axis]
        }
    }

    /// Marks the trace as a point's when the box has no size, else sets its extents (`CM_BoxTrace`).
    mutating func setExtents() {
        if size.mins.x == 0, size.mins.y == 0, size.mins.z == 0 {
            isPoint = true
            extents = .zero
        } else {
            isPoint = false
            extents = size.maxs
        }
    }

    /// Returns the corner of the box that meets a plane first (`offsets[signbits]`).
    ///
    /// - Parameter signBits: The plane's sign bits.
    /// - Returns: For each axis, the least corner's coordinate where the normal is positive, else the greatest's.
    func offset(_ signBits: UInt8) -> Vector3 {
        Vector3(
            signBits & 1 == 0 ? size.mins.x : size.maxs.x, signBits & 2 == 0 ? size.mins.y : size.maxs.y,
            signBits & 4 == 0 ? size.mins.z : size.maxs.z)
    }

    /// Returns a plane's distance pushed out by the box's corner or the capsule's radius, as the brush tests
    /// adjust it.
    ///
    /// - Parameter plane: The plane.
    /// - Returns: For a capsule, `|normal · offset| + distance + radius`; for a box, `distance − offset · normal`.
    func adjustedDistance(_ plane: ClipPlane) -> Float {
        guard sphere.use else { return plane.distance - offset(plane.signBits).dot(plane.normal) }
        // find the closest point on the capsule to the plane
        var reach = plane.normal.dot(sphere.offset)
        if reach < 0 { reach = -reach }
        // adjust the plane distance apropriately for radius
        return reach + plane.distance + sphere.radius
    }
}
