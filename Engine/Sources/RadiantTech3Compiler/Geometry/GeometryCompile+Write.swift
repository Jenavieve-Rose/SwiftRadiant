// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: IsTriangleDegenerate, SurfaceAsTriFan, SurfaceAsTristrip, EmitPlanarSurf and EmitPatchSurf, id's
// q3map/surface.c

import RadiantBSP

extension GeometryCompile {
    /// The doubled area below which a triangle counts as a sliver (`COLINEAR_AREA`).
    static let colinearArea: Float = 10

    /// Writes a surface with its vertices, indexes and light definition (`EmitPlanarSurf`, `EmitPatchSurf`).
    ///
    /// - Parameter surface: The surface.
    mutating func emit(_ surface: DrawSurface) {
        var verts = surface.verts
        for index in verts.indices { verts[index].color = SIMD4(repeating: 255) }
        var indexes: [Int] = []
        var indexCount: Int?
        var kind = BSPSurfaceKind.planar
        var patchSize = (0, 0)
        var recordSubdivisions = 0
        switch surface.kind {
        case .face: (indexes, indexCount) = Self.stripIndexes(&verts, asID: options.fixesRitualBugs)
        case .patch(let width, let height):
            kind = .patch
            patchSize = (width, height)
            recordSubdivisions = Int(surface.subdivisions)
        case .flare: kind = .flare
        case .model(let modelIndexes):
            kind = .triangleSoup
            indexes = modelIndexes
        }
        let firstVertex = bsp.drawVerts.count
        let firstIndex = bsp.drawIndexes.count
        bsp.drawVerts += verts.map {
            BSPDrawVertex(
                position: $0.xyz, textureCoordinates: $0.st, lightmapCoordinates: $0.lightmap, normal: $0.normal,
                color: $0.color)
        }
        bsp.drawIndexes += indexes
        let rectangle = surface.lightmapRectangle
        bsp.surfaces.append(
            BSPSurface(
                shader: emitShader(surface.shader, subdivisions: recordSubdivisions), fog: surface.fog, kind: kind,
                firstVertex: firstVertex, vertexCount: verts.count, firstIndex: firstIndex,
                indexCount: indexCount ?? indexes.count, lightmap: surface.lightmap,
                lightmapX: Int(rectangle[0]), lightmapY: Int(rectangle[1]), lightmapWidth: Int(rectangle[2]),
                lightmapHeight: Int(rectangle[3]), lightmapOrigin: surface.lightmapOrigin,
                lightmapSVector: surface.lightmapVectors[0], lightmapTVector: surface.lightmapVectors[1],
                lightmapNormal: surface.lightmapVectors[2], patchWidth: patchSize.0, patchHeight: patchSize.1,
                subdivisions: surface.subdivisions))
        bsp.lightDefs.append(lightDefinition(for: surface))
    }

    /// How a surface gives light, one record per surface as Ritual's compiler writes them.
    ///
    /// Ritual's files never mark a record two-sided, `cull none` shaders included (`edenfence` in
    /// `homes2evil.bsp`, `branch` in `swamp1.bsp`), and a baked model's surface whose shader has no image gets
    /// black where a face gets white (`swbranch2`, `edentree2leaf`).
    ///
    /// - Parameter surface: The surface.
    /// - Returns: The record.
    private func lightDefinition(for surface: DrawSurface) -> BSPLightDef {
        let info = shaders[surface.shader]
        let resolution =
            surface.lightmap < 0 ? 0 : (info.lightmapSampleSize != 0 ? info.lightmapSampleSize : options.sampleSize)
        return BSPLightDef(
            intensity: Int(info.value), angle: Int(info.lightAngle), lightmapResolution: resolution,
            twoSided: false, linear: false,
            color: info.lightColor ?? (surface.isModel && !info.hasImage ? .zero : info.color), falloff: 0,
            backsplashFraction: info.backsplashFraction, backsplashDistance: info.backsplashDistance,
            subdivide: info.lightSubdivide, autosprite: info.autosprite)
    }

    /// Whether three of a face's vertices make a sliver or a backwards triangle (`IsTriangleDegenerate`).
    ///
    /// - Parameters:
    ///   - verts: The face's vertices.
    ///   - a: The first corner.
    ///   - b: The second corner.
    ///   - c: The third corner.
    /// - Returns: Whether the triangle is degenerate.
    private static func isDegenerate(_ verts: [DrawVertex], _ a: Int, _ b: Int, _ c: Int) -> Bool {
        let cross = GeometryMath.cross(verts[b].xyz - verts[a].xyz, verts[c].xyz - verts[a].xyz)
        return GeometryMath.length(cross) < colinearArea
    }

    /// The indexes of a face as one strip of triangles from the first rotation that has no sliver
    /// (`SurfaceAsTristrip`), or as a fan around a new centre vertex when none works (`SurfaceAsTriFan`).
    ///
    /// - Parameters:
    ///   - verts: The face's vertices; the centre is added when a fan is used.
    ///   - asID: Whether a fan gets only its own triangles, as id's released source writes it
    ///     (``GeometryOptions/fixesRitualBugs``), not Ritual's three times as many.
    /// - Returns: The indexes written and, for a fan, how many the surface uses.
    static func stripIndexes(_ verts: inout [DrawVertex], asID: Bool) -> (written: [Int], used: Int?) {
        let count = verts.count
        let needed = (count - 2) * 3
        for rotate in 0..<count {
            var indexes: [Int] = []
            var index = 0
            while index < count - 2 - index {
                let a = (count - 1 - index + rotate) % count
                let b = (index + rotate) % count
                let c = (count - 2 - index + rotate) % count
                if isDegenerate(verts, a, b, c) { break }
                indexes += [a, b, c]
                if index + 1 != count - 1 - index {
                    let d = (count - 2 - index + rotate) % count
                    let e = (index + 1 + rotate) % count
                    // A triangle's second pass is degenerate, but its one triangle is already all it needs.
                    if isDegenerate(verts, d, b, e) { break }
                    indexes += [d, b, e]
                }
                index += 1
            }
            // id's test is only the count: a strip that stops after its last needed triangle is done.
            if indexes.count == needed { return (indexes, nil) }
        }
        return (fanIndexes(&verts, asID: asID), count * 3)
    }

    /// Adds a centre vertex and returns a fan of triangles around it (`SurfaceAsTriFan`).
    ///
    /// Ritual's compiler has the loop id's source marks `FIXME`: it runs to three times the vertex count, so it
    /// writes three times the fan's triangles, whose second index runs past the face's vertices, and the
    /// surface uses only the first third. Ritual's files keep the rest in the index lump (310 fans and 12030
    /// unused indexes in `homes2evil.bsp`, 27 and 708 in `swamp1.bsp`). With `asID` the loop stops at the
    /// vertex count, as in id's released source.
    ///
    /// - Parameters:
    ///   - verts: The face's vertices.
    ///   - asID: Whether to write only the fan's own triangles.
    /// - Returns: The indexes written.
    private static func fanIndexes(_ verts: inout [DrawVertex], asID: Bool) -> [Int] {
        let count = verts.count
        var middle = DrawVertex()
        var colour = SIMD4<Int>.zero
        for vertex in verts {
            middle.xyz += vertex.xyz
            middle.st += vertex.st
            middle.lightmap += vertex.lightmap
            colour &+= SIMD4<Int>(truncatingIfNeeded: vertex.color)
        }
        middle.xyz /= Float(count)
        middle.st /= Float(count)
        middle.lightmap /= Float(count)
        middle.color = SIMD4<UInt8>(truncatingIfNeeded: colour / count)
        middle.normal = verts[0].normal
        verts.append(middle)
        return (0..<(asID ? count : count * 3)).flatMap { [count, $0, ($0 + 1) % count] }
    }
}
