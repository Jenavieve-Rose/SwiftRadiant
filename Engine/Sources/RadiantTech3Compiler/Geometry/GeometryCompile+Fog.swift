// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ChopFaceByBrush and FogDrawSurfs, id's q3map/fog.c

import RadiantBSP

extension GeometryCompile {
    /// Gives each surface inside a fog brush that fog, cutting faces at the brush and adding the outside parts
    /// as surfaces of their own (`FogDrawSurfs`).
    ///
    /// Patches that reach into a fog take it whole rather than being cut (`ChopPatchByBrush` is not ported).
    ///
    /// - Parameters:
    ///   - surfaces: The world's surfaces.
    ///   - brushes: The world's brushes.
    /// - Returns: The surfaces, with the outside parts at the end.
    mutating func fogSurfaces(_ surfaces: [DrawSurface], brushes: [Brush]) -> [DrawSurface] {
        var result = surfaces
        for (number, brush) in brushes.enumerated() where brush.contents & Self.fogContents != 0 {
            guard
                let fogShader = brush.sides.compactMap(\.shader).first(where: {
                    shaders[$0].contents & Self.fogContents != 0
                })
            else { continue }
            var visibleSide = -1
            let fogNumber = bsp.fogs.count
            let baseCount = result.count
            for index in 0..<baseCount {
                var bounds = Bounds()
                for vertex in result[index].verts { bounds.add(vertex.xyz) }
                guard
                    (0..<3).allSatisfy({
                        bounds.mins[$0] <= brush.bounds.maxs[$0] && bounds.maxs[$0] >= brush.bounds.mins[$0]
                    })
                else { continue }
                if let side = result[index].side, side.brush == number, side.side <= 6 {
                    visibleSide = side.side
                }
                // A patch or baked model takes the fog whole (id fog.c, `miscModel`).
                if result[index].isPatch || result[index].isModel {
                    result[index].fog = fogNumber
                } else if chop(&result, index: index, by: brush, brushes: brushes) {
                    result[index].fog = fogNumber
                }
            }
            bsp.fogs.append(BSPFog(shader: shaders[fogShader].name, brush: number, visibleSide: visibleSide))
        }
        return result
    }

    /// Cuts a face by a fog brush's sides, keeping the inside and adding the outside pieces
    /// (`ChopFaceByBrush`).
    ///
    /// - Parameters:
    ///   - surfaces: The surfaces; outside pieces are appended.
    ///   - index: The face's index.
    ///   - brush: The fog brush.
    ///   - brushes: The world's brushes.
    /// - Returns: Whether some of the face is inside.
    private func chop(_ surfaces: inout [DrawSurface], index: Int, by brush: Brush, brushes: [Brush]) -> Bool {
        guard let reference = surfaces[index].side else { return false }
        var winding = Winding(points: surfaces[index].verts.map(\.xyz))
        var outside: [Winding] = []
        for side in brush.sides where !side.isBackSide {
            if reference.plane == side.plane { return false }
            if reference.plane ^ 1 == side.plane { continue }
            let plane = planes[side.plane]
            let parts = winding.clip(
                normal: plane.normal, distance: plane.distance, epsilon: GeometryConstants.onEpsilon)
            guard let back = parts.back else { return false }
            if let front = parts.front { outside.append(front) }
            winding = back
        }
        for piece in outside { surfaces.append(surface(for: reference, winding: piece, brushes: brushes)) }
        let fog = surfaces[index].fog
        surfaces[index] = surface(for: reference, winding: winding, brushes: brushes, isSnapped: false)
        surfaces[index].fog = fog
        return true
    }
}
