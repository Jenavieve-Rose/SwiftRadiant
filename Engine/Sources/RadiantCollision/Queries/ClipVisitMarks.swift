// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the checkcount fields of cbrush_t and cPatch_t and clipMap_t.checkcount, the reference's
// engine/qcommon/cm_local.h
/// The marks one query keeps so that it tests each brush and patch once, though several leafs list it.
///
/// The reference stamps a counter it increments per query (`cm.checkcount`) into each brush and patch it
/// tests. The clip map is shared here, so the stamps live in a value each task owns and reuses: start each query
/// with ``beginQuery()``, then ``visitBrush(_:)`` or ``visitPatch(_:)`` returns `true` the first time only.
///
/// ```swift
/// var marks = ClipVisitMarks(map: clip)
/// marks.beginQuery()
/// if marks.visitBrush(brush) { test(brush) }
/// ```
public struct ClipVisitMarks: Sendable {
    /// The query stamp each brush was last visited in, box hull included.
    private var brushStamps: [UInt32]
    /// The query stamp each patch source was last visited in.
    private var patchStamps: [UInt32]
    /// The current query's stamp; 0 marks nothing.
    private var stamp: UInt32 = 0

    /// Creates marks sized for a map.
    ///
    /// - Parameter map: The clip map the queries run on.
    public init(map: ClipMap) {
        brushStamps = [UInt32](repeating: 0, count: map.brushes.count)
        patchStamps = [UInt32](repeating: 0, count: map.patchSources.count)
    }

    /// Returns `true` if the marks have a slot for every brush and patch of a map.
    ///
    /// - Parameter map: The clip map.
    /// - Returns: `true` if the marks were made for a map with as many brushes and patches.
    public func fits(_ map: ClipMap) -> Bool {
        brushStamps.count == map.brushes.count && patchStamps.count == map.patchSources.count
    }

    /// Starts a query: every brush and patch is unvisited again (`cm.checkcount++`).
    public mutating func beginQuery() {
        stamp &+= 1
        if stamp == 0 {
            for index in brushStamps.indices { brushStamps[index] = 0 }
            for index in patchStamps.indices { patchStamps[index] = 0 }
            stamp = 1
        }
    }

    /// Marks a brush visited in this query.
    ///
    /// - Parameter brush: The brush's index in ``ClipMap/brushes``.
    /// - Returns: `true` if this query had not visited it; otherwise, `false`.
    public mutating func visitBrush(_ brush: Int) -> Bool {
        if brushStamps[brush] == stamp { return false }
        brushStamps[brush] = stamp
        return true
    }

    /// Marks a patch visited in this query.
    ///
    /// - Parameter patch: The patch's index in ``ClipMap/patchSources``.
    /// - Returns: `true` if this query had not visited it; otherwise, `false`.
    public mutating func visitPatch(_ patch: Int) -> Bool {
        if patchStamps[patch] == stamp { return false }
        patchStamps[patch] = stamp
        return true
    }
}
