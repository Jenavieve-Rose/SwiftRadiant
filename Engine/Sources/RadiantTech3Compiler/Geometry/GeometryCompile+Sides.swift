// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ClipSideIntoTree_r, ClipSidesIntoTree, SubdivideDrawSurf and SubdivideDrawSurfs, id's
// q3map/surface.c

extension GeometryCompile {
    /// The content flag of a fog brush (`CONTENTS_FOG`).
    static let fogContents: UInt32 = 1 << 6

    /// The surface flag of a face that draws nothing (`SURF_NODRAW`).
    static let noDrawFlag: UInt32 = 1 << 7

    /// Ritual's surface flag of a face that casts a shadow (`SURF_CASTSHADOW`).
    ///
    /// A `nodraw` face that casts a shadow is still written as a surface: `swamp1.bsp` has 12 `caulkshadow`
    /// surfaces (nodraw, nolightmap, castshadow), with no lightmap.
    static let castShadowFlag: UInt32 = 1 << 6

    /// Sets each side's visible hull from its pieces in open leaves (the hull part of `ClipSidesIntoTree`).
    ///
    /// - Parameters:
    ///   - entity: The entity's number.
    ///   - tree: The tree.
    mutating func clipSides(entity: Int, tree: BSPTree) {
        for brush in entities[entity].brushes.indices {
            for index in entities[entity].brushes[brush].sides.indices {
                let side = entities[entity].brushes[brush].sides[index]
                guard let winding = side.winding else { continue }
                var hull: Winding?
                clip(winding, plane: side.plane, node: tree.head, tree: tree, hull: &hull)
                entities[entity].brushes[brush].sides[index].visibleHull = hull
            }
        }
    }

    /// Cuts a side's polygon down the tree, adding the pieces in open leaves to the hull
    /// (`ClipSideIntoTree_r`).
    ///
    /// - Parameters:
    ///   - winding: The polygon or piece.
    ///   - plane: The side's plane.
    ///   - node: The node's number.
    ///   - tree: The tree.
    ///   - hull: The hull so far.
    private func clip(_ winding: Winding, plane: Int, node: Int, tree: BSPTree, hull: inout Winding?) {
        let current = tree.nodes[node]
        guard current.plane != GeometryConstants.leafPlane else {
            if !current.isOpaque { winding.add(toHull: &hull, normal: planes[plane].normal) }
            return
        }
        if plane == current.plane {
            clip(winding, plane: plane, node: current.children[0], tree: tree, hull: &hull)
            return
        }
        if plane == current.plane ^ 1 {
            clip(winding, plane: plane, node: current.children[1], tree: tree, hull: &hull)
            return
        }
        let split = planes[current.plane]
        let parts = winding.clip(normal: split.normal, distance: split.distance, epsilon: GeometryConstants.onEpsilon)
        if let front = parts.front { clip(front, plane: plane, node: current.children[0], tree: tree, hull: &hull) }
        if let back = parts.back { clip(back, plane: plane, node: current.children[1], tree: tree, hull: &hull) }
    }

    /// The surfaces of the visible sides, with an inside face for each fog side (the surface part of
    /// `ClipSidesIntoTree`).
    ///
    /// Two things differ from id's code, as Ritual's files show. Bevel sides that have a polygon are written:
    /// only the sides of brushes moved to an origin have one (see ``MapLoader``), and `swamp1.bsp` and
    /// `homes2evil.bsp` hold those zero-area faces (9 and 73). And an `autosprite` side is written from its
    /// visible hull, not its whole polygon: `homes2evil.bsp`'s `spr_pinlight` faces start at the hull's first
    /// point.
    ///
    /// - Parameter entity: The entity's number.
    /// - Returns: The surfaces in q3map's order.
    func sideSurfaces(entity: Int) -> [DrawSurface] {
        let brushes = entities[entity].brushes
        var surfaces: [DrawSurface] = []
        for (brushIndex, brush) in brushes.enumerated() {
            for (index, side) in brush.sides.enumerated() {
                guard side.winding != nil, let winding = side.visibleHull, let shader = side.shader
                else { continue }
                let info = shaders[shader]
                if info.surfaceFlags & Self.noDrawFlag != 0 && info.surfaceFlags & Self.castShadowFlag == 0 { continue }
                let reference = SideReference(brush: brushIndex, side: index, plane: side.plane)
                surfaces.append(surface(for: reference, winding: winding, brushes: brushes))
                guard info.contents & Self.fogContents != 0 else { continue }
                var inside = reference
                inside.plane ^= 1
                surfaces.append(surface(for: inside, winding: winding.reversed, brushes: brushes))
            }
        }
        return surfaces
    }

    /// Cuts surfaces whose shader asks for it into a grid (`SubdivideDrawSurfs`).
    ///
    /// - Parameters:
    ///   - surfaces: The entity's surfaces.
    ///   - brushes: The entity's brushes.
    /// - Returns: The surfaces, each cut one replaced by its pieces at the end.
    func subdivide(_ surfaces: [DrawSurface], brushes: [Brush]) -> [DrawSurface] {
        var result = surfaces
        for index in surfaces.indices {
            guard let reference = surfaces[index].side,
                let shader = brushes[reference.brush].sides[reference.side].shader
            else { continue }
            let info = shaders[shader]
            if shaders[surfaces[index].shader].autosprite || info.autosprite || info.subdivisions == 0 { continue }
            let winding = Winding(points: surfaces[index].verts.map(\.xyz))
            result[index].verts = []
            subdivide(winding, size: info.subdivisions, like: surfaces[index], brushes: brushes, into: &result)
        }
        return result
    }

    /// Cuts one polygon on grid lines, adding a surface for each piece (`SubdivideDrawSurf`).
    ///
    /// - Parameters:
    ///   - winding: The polygon.
    ///   - size: The grid's spacing.
    ///   - original: The surface being cut.
    ///   - brushes: The entity's brushes.
    ///   - result: The surfaces so far.
    private func subdivide(
        _ winding: Winding, size: Float, like original: DrawSurface, brushes: [Brush], into result: inout [DrawSurface]
    ) {
        var current = winding
        let bounds = winding.bounds
        for axis in 0..<3 {
            let low = Int32(Double(bounds.mins[axis] / size).rounded(.down) * Double(size))
            let high = Int32(Double(bounds.maxs[axis] / size).rounded(.up) * Double(size))
            guard Float(high - low) > size else { continue }
            var normal = Vec3.zero
            normal[axis] = -1
            let distance = -(Float(low) + size)
            let parts = current.clip(normal: normal, distance: distance, epsilon: 0.1)
            switch (parts.front, parts.back) {
            case (nil, .some(let back)): current = back
            case (.some(let front), nil): current = front
            case (.some(let front), .some(let back)):
                subdivide(front, size: size, like: original, brushes: brushes, into: &result)
                subdivide(back, size: size, like: original, brushes: brushes, into: &result)
                return
            case (nil, nil): return
            }
        }
        guard let reference = original.side else { return }
        var piece = surface(for: reference, winding: current, brushes: brushes)
        piece.fog = original.fog
        result.append(piece)
    }
}
