// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_TestBoxInBrush, CM_TestInLeaf and CM_PositionTest, the reference's engine/qcommon/cm_trace.c
import RadiantFoundation

extension ClipMap {
    /// Tests whether the box at the trace's start is inside one brush (`CM_TestBoxInBrush`).
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - work: The trace; marked all in solid when the box is inside.
    func testBoxInBrush(_ brush: TraceBrush, _ work: inout TraceWork) {
        guard brush.sideCount != 0 else { return }
        // special test for axial
        let bounds = work.bounds
        if bounds.mins.x > brush.maxs.x || bounds.mins.y > brush.maxs.y || bounds.mins.z > brush.maxs.z
            || bounds.maxs.x < brush.mins.x || bounds.maxs.y < brush.mins.y || bounds.maxs.z < brush.mins.z
        {
            return
        }
        // the first six planes are the axial planes, so we only need to test the remainder
        for side in 6..<max(brush.sideCount, 6) {
            let plane = sidePlane(brush, side)
            let d1 = work.start.dot(plane.normal) - work.adjustedDistance(plane)
            // if completely in front of face, no intersection
            if d1 > 0 { return }
        }
        // inside this brush
        work.trace.startSolid = true
        work.trace.allSolid = true
        work.trace.fraction = 0
        work.trace.contents = brush.contents
    }

    /// Tests the box at the trace's start against every brush and curve of a leaf not yet tested
    /// (`CM_TestInLeaf`).
    ///
    /// - Parameters:
    ///   - leaf: The leaf, or a model's.
    ///   - work: The trace.
    ///   - context: The caller's scratch.
    func testInLeaf(_ leaf: ClipLeaf, _ work: inout TraceWork, _ context: inout TraceContext) {
        // test box position against all brushes in the leaf
        for entry in leaf.leafBrushRange {
            let index = leafBrushes[entry]
            // already checked this brush in another leaf
            guard context.marks.visitBrush(index) else { continue }
            let brush = traceBrush(index, box: work.box)
            if brush.contents.isDisjoint(with: work.contents) { continue }
            testBoxInBrush(brush, &work)
            if work.trace.allSolid { return }
        }
        // test against all patches
        guard work.curves.collide else { return }
        for entry in leaf.leafSurfaceRange {
            let patch = surfacePatches[leafSurfaces[entry]]
            guard patch >= 0, context.marks.visitPatch(patch) else { continue }
            if patchSources[patch].contents.isDisjoint(with: work.contents) { continue }
            if patchCollides[patch].positionTest(work, &context.crossings) {
                work.trace.fraction = 0
                work.trace.startSolid = true
                work.trace.allSolid = true
                return
            }
        }
    }

    /// Tests the box at the trace's start against the world (`CM_PositionTest`).
    ///
    /// The leafs a box one unit larger touches are listed first, up to
    /// ``TraceContext/maximumPositionLeafCount``, then tested in the order the tree gave them.
    ///
    /// - Parameters:
    ///   - work: The trace.
    ///   - context: The caller's scratch.
    func positionTest(_ work: inout TraceWork, _ context: inout TraceContext) {
        // identify the leafs we are touching
        var mins = work.start + work.size.mins
        var maxs = work.start + work.size.maxs
        mins -= 1
        maxs += 1
        context.positionLeafCount = 0
        boxLeafs(mins: mins, maxs: maxs, node: 0) { leaf in context.storePositionLeaf(leaf) }
        // test the contents of the leafs
        for slot in 0..<context.positionLeafCount {
            testInLeaf(leafs[context.positionLeafs[slot]], &work, &context)
            if work.trace.allSolid { break }
        }
    }
}
