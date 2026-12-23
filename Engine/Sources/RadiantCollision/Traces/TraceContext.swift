// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: clipMap_t.checkcount (the reference's engine/qcommon/cm_local.h); the leaf list of CM_PositionTest
// (cm_trace.c, MAX_POSITION_LEAFS); the frontFacing and intersection arrays of
// CM_TracePointThroughPatchCollide and the cross array of CM_PositionTestInPatchCollide (cm_patch.c)
/// The memory one caller's traces reuse, one trace after another (design audit A4.1).
///
/// The reference keeps its marks in the shared map and its lists on the stack. Here the map never changes, and
/// everything a trace writes besides its result lives in a context that the caller owns and passes `inout`: the
/// marks that stop a brush or curve being tested twice, the leafs of a position test, and the curves' per-plane
/// scratch. A context sized for a map makes a trace on that map allocate nothing. Each task that traces at the
/// same time as others needs its own.
///
/// ```swift
/// var context = TraceContext(map: clip)
/// for step in steps { results.append(try clip.trace(from: step.start, to: step.end, mask: .solid,
///                                                   context: &context)) }
/// ```
public struct TraceContext: Sendable {
    /// The most leafs a position test looks in (`MAX_POSITION_LEAFS`).
    public static let maximumPositionLeafCount = 1024

    /// Which curves stop traces; the reference's defaults until the caller sets its settings.
    public var curves = TraceCurves.standard

    /// The marks that stop one trace testing a brush or curve twice.
    var marks: ClipVisitMarks
    /// The leafs a position test found, the first ``positionLeafCount`` of them valid.
    var positionLeafs: [Int]
    /// How many of ``positionLeafs`` the current position test found.
    var positionLeafCount = 0
    /// For each plane of a curve, whether a point's start is in front of it (`frontFacing`).
    var frontFacing: [Bool]
    /// For each plane of a curve, where a point's way crosses it (`intersection`).
    var intersections: [Float]
    /// For each plane of a curve, which side of it a box is on: 0 behind, 1 in front, 2 across (`cross`).
    var crossings: [UInt8]

    /// Creates a context sized for a map.
    ///
    /// - Parameter map: The clip map the traces run on.
    public init(map: ClipMap) {
        marks = ClipVisitMarks(map: map)
        positionLeafs = [Int](repeating: 0, count: Self.maximumPositionLeafCount)
        frontFacing = [Bool](repeating: false, count: map.largestPatchPlaneCount)
        intersections = [Float](repeating: 0, count: map.largestPatchPlaneCount)
        crossings = [UInt8](repeating: 0, count: map.largestPatchPlaneCount)
    }

    /// Makes the context fit a map, which allocates only when it was made for another.
    ///
    /// - Parameter map: The clip map the next trace runs on.
    mutating func prepare(for map: ClipMap) {
        guard !marks.fits(map) || frontFacing.count < map.largestPatchPlaneCount else { return }
        let curves = curves
        self = TraceContext(map: map)
        self.curves = curves
    }

    /// Adds a leaf to the position test's list, or drops it when the list is full (`CM_StoreLeafs`).
    ///
    /// - Parameter leaf: The leaf's index.
    mutating func storePositionLeaf(_ leaf: Int) {
        guard positionLeafCount < positionLeafs.count else { return }
        positionLeafs[positionLeafCount] = leaf
        positionLeafCount += 1
    }
}
