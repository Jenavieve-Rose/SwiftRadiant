// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

// Follows: engine/qcommon/cm_patch.c:CM_AddFacetBevels

extension PatchCollideBuilder {
    /// Adds the planes that keep a box from poking past a facet's edges: the axial planes of its box, the
    /// slanted axials through its non-axial edges, and last its own plane turned round (`CM_AddFacetBevels`).
    ///
    /// When the borders cut the whole plane away, the facet keeps its borders and gets no bevels, as in the
    /// reference.
    ///
    /// - Parameter facet: The facet, already valid.
    /// - Throws: `EngineError.drop(_:)` when the table, the facet or a winding is full.
    mutating func addBevels(_ facet: inout FacetDraft) throws(EngineError) {
        let surface = table.planes[facet.surfacePlane]
        var winding = try PatchWinding(plane: surface.normal, distance: surface.distance)
        for slot in 0..<facet.numBorders where facet.planes[slot] != facet.surfacePlane {
            let (normal, distance) = facingPlane(facet.planes[slot], inward: facet.inward[slot])
            guard try winding.chop(normal: normal, distance: distance, epsilon: 0.1) else { return }
        }
        try addAxialBevels(&facet, box: winding.bounds)
        for corner in winding.points.indices {
            try addEdgeBevels(&facet, winding: winding, corner: corner)
        }
        // add opposite plane
        try facet.set(facet.numBorders, plane: facet.surfacePlane, inward: true, noAdjust: false)
        facet.numBorders += 1
    }

    /// Adds the six axial planes of the facet's box that it doesn't have yet.
    private mutating func addAxialBevels(_ facet: inout FacetDraft, box: Bounds) throws(EngineError) {
        for axis in 0..<3 {
            for direction: Float in [-1, 1] {
                var normal = Vector3.zero
                normal[axis] = direction
                let distance = direction == 1 ? box.maximum[axis] : -box.minimum[axis]
                if isKnown(facet, normal: normal, distance: distance) { continue }
                let found = try table.findPlane2(normal: normal, distance: distance)
                try facet.set(facet.numBorders, plane: found.index, inward: found.flipped, noAdjust: false)
                facet.numBorders += 1
            }
        }
    }

    /// Adds the slanted axial planes through one non-axial edge that have the whole winding behind them.
    private mutating func addEdgeBevels(
        _ facet: inout FacetDraft, winding: PatchWinding, corner j: Int
    ) throws(EngineError) {
        let points = winding.points
        var edge = points[j] - points[(j + 1) % points.count]
        if PatchMath.normalize(&edge) < 0.5 { return }  // degenerate edge
        PatchPlaneTable.snap(&edge)
        if (0..<3).contains(where: { edge[$0] == -1 || edge[$0] == 1 }) { return }  // only non-axial edges
        for axis in 0..<3 {
            for direction: Float in [-1, 1] {
                var axial = Vector3.zero
                axial[axis] = direction
                var normal = PatchMath.cross(edge, axial)
                if PatchMath.normalize(&normal) < 0.5 { continue }
                let distance = PatchMath.dot(points[j], normal)
                // a proper edge bevel has every point of the winding behind it
                if points.contains(where: { Double(PatchMath.dot($0, normal) - distance) > 0.1 }) { continue }
                if isKnown(facet, normal: normal, distance: distance) { continue }
                try addEdgeBevel(&facet, winding: winding, normal: normal, distance: distance)
            }
        }
    }

    /// Adds one edge bevel's plane to the table, and to the facet unless it cuts the winding away.
    ///
    /// The plane stays in the table even when the facet drops it, as in the reference.
    private mutating func addEdgeBevel(
        _ facet: inout FacetDraft, winding: PatchWinding, normal: Vector3, distance: Float
    ) throws(EngineError) {
        let found = try table.findPlane2(normal: normal, distance: distance)
        try facet.set(facet.numBorders, plane: found.index, inward: found.flipped, noAdjust: false)
        var chopped = winding
        let plane = table.planes[found.index]
        var newNormal = plane.normal
        var newDistance = plane.distance
        if !found.flipped {
            newNormal = newNormal.negated
            newDistance = -newDistance
        }
        guard try chopped.chop(normal: newNormal, distance: newDistance, epsilon: 0.1) else { return }  // invalid
        facet.numBorders += 1
    }

    /// Returns whether a plane is the facet's own or one of its borders, either way round (`CM_PlaneEqual`).
    private func isKnown(_ facet: FacetDraft, normal: Vector3, distance: Float) -> Bool {
        let surface = table.planes[facet.surfacePlane]
        if PatchPlaneTable.planeEqual(surface, normal: normal, distance: distance) != nil { return true }
        return (0..<facet.numBorders).contains { slot in
            PatchPlaneTable.planeEqual(table.planes[facet.planes[slot]], normal: normal, distance: distance) != nil
        }
    }
}
