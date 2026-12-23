// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: AllocateLightmapForPatch, AllocateLightmapForSurface and AllocateLightmaps, id's q3map/lightmaps.c

extension GeometryCompile {
    /// Gives each surface of an entity its lightmap block, shader name by shader name in the order the names
    /// first appear and, within a name, newest surface first (`AllocateLightmaps`).
    ///
    /// q3map groups by `shaderInfo`, and Ritual's compiler keeps one per name: a face whose detail or other
    /// variant has its own record in the shader lump still goes with the name's other faces. Grouping so puts
    /// every block where Ritual's files have it (all 8052 in `homes2evil.bsp`, all 2541 in `swamp1.bsp`);
    /// grouping by shader record puts none there. Ritual's compiler has no vertex-lit flag, so every surface
    /// without `nolightmap` gets a block.
    ///
    /// - Parameter surfaces: The entity's surfaces.
    mutating func allocateLightmaps(_ surfaces: inout [DrawSurface]) {
        var order: [String] = []
        var groups: [String: [Int]] = [:]
        // A baked model has no lightmap: the light stage lights its vertices (id lightmaps.c, `miscModel`).
        for index in surfaces.indices where !surfaces[index].verts.isEmpty && !surfaces[index].isModel {
            if let side = surfaces[index].side { surfaces[index].lightmapVectors[2] = planes[side.plane].normal }
            let name = shaders[surfaces[index].shader].name.lowercased()
            if groups[name] == nil { order.append(name) }
            groups[name, default: []].append(index)
        }
        for name in order {
            for index in (groups[name] ?? []).reversed() {
                if shaders[surfaces[index].shader].surfaceFlags & LightmapAllocator.noLightmapFlag != 0 {
                    surfaces[index].lightmap = -1
                } else if surfaces[index].isPatch {
                    allocatePatchLightmap(&surfaces[index])
                } else {
                    allocateFaceLightmap(&surfaces[index])
                }
            }
        }
    }

    /// The units per lightmap texel for a shader.
    ///
    /// - Parameter shader: The shader's index.
    /// - Returns: The shader's own size, else the compile's.
    private func sampleSize(_ shader: Int) -> Int {
        let own = shaders[shader].lightmapSampleSize
        return own != 0 ? own : options.sampleSize
    }

    /// Gives a patch the block its lightmap-sized mesh needs and sets its control points' lightmap coordinates
    /// (`AllocateLightmapForPatch`).
    ///
    /// - Parameter surface: The patch.
    private mutating func allocatePatchLightmap(_ surface: inout DrawSurface) {
        guard case .patch(let patchWidth, let patchHeight) = surface.kind else { return }
        var mesh = Mesh(width: patchWidth, height: patchHeight, verts: surface.verts).subdivided(
            maxError: 8, minLength: 999)
        mesh.putOnCurve()
        let quads = mesh.withoutLinearColumnsAndRows().subdividedQuads(
            minLength: Float(sampleSize(surface.shader)), maxSize: LightmapAllocator.size)
        let (width, height) = (quads.width, quads.height)
        let spot = lightmaps.place(width: width, height: height)
        surface.lightmap = spot.page
        surface.lightmapRectangle = SIMD4(Int32(spot.x), Int32(spot.y), Int32(width), Int32(height))
        let size = Float(LightmapAllocator.size)
        for column in 0..<patchWidth {
            let k = min((0..<width).first { quads.originalWidths[$0] >= column } ?? (width - 1), width - 1)
            let s = Float(spot.x + k)
            for row in 0..<patchHeight {
                let l = min((0..<height).first { quads.originalHeights[$0] >= row } ?? (height - 1), height - 1)
                let t = Float(spot.y + l)
                surface.verts[column + row * patchWidth].lightmap = SIMD2((s + 0.5) / size, (t + 0.5) / size)
            }
        }
    }

    /// Gives a face a block from its bounds projected on its main axis and sets its lightmap vectors
    /// (`AllocateLightmapForSurface`).
    ///
    /// - Parameter surface: The face.
    private mutating func allocateFaceLightmap(_ surface: inout DrawSurface) {
        guard let side = surface.side else { return }
        let sample = Float(sampleSize(surface.shader))
        let plane = planes[side.plane]
        let (mins, cells) = Self.lightmapCells(surface.verts, sample: sample)
        let magnitude = SIMD3(abs(plane.normal.x), abs(plane.normal.y), abs(plane.normal.z))
        let axis = magnitude.x >= magnitude.y && magnitude.x >= magnitude.z ? 0 : (magnitude.y >= magnitude.z ? 1 : 2)
        let (sAxis, tAxis) = axis == 0 ? (1, 2) : (axis == 1 ? (0, 2) : (0, 1))
        var vectors = [Vec3.zero, Vec3.zero]
        vectors[0][sAxis] = Float(1.0 / Double(sample))
        vectors[1][tAxis] = Float(1.0 / Double(sample))
        var width = cells[sAxis]
        var height = cells[tAxis]
        if width > LightmapAllocator.size {
            vectors[0] *= Float(LightmapAllocator.size) / Float(width)
            width = LightmapAllocator.size
        }
        if height > LightmapAllocator.size {
            vectors[1] *= Float(LightmapAllocator.size) / Float(height)
            height = LightmapAllocator.size
        }
        let spot = lightmaps.place(width: width, height: height)
        surface.lightmap = spot.page
        surface.lightmapRectangle = SIMD4(Int32(spot.x), Int32(spot.y), Int32(width), Int32(height))
        Self.setLightmapCoordinates(&surface, mins: mins, vectors: vectors, spot: SIMD2(spot.x, spot.y))
        Self.setLightmapProjection(&surface, mins: mins, vectors: vectors, plane: plane, axis: axis)
    }

    /// The bounds of a face in lightmap texels, grown to whole texels.
    ///
    /// - Parameters:
    ///   - verts: The face's vertices.
    ///   - sample: The units per texel.
    /// - Returns: The lower corner, and the texels needed along each world axis.
    private static func lightmapCells(_ verts: [DrawVertex], sample: Float) -> (mins: Vec3, cells: SIMD3<Int>) {
        var bounds = Bounds()
        for vertex in verts { bounds.add(vertex.xyz) }
        var mins = Vec3.zero
        var cells = SIMD3<Int>.zero
        for axis in 0..<3 {
            mins[axis] = Float(Double(sample) * Double(bounds.mins[axis] / sample).rounded(.down))
            let maxs = Float(Double(sample) * Double(bounds.maxs[axis] / sample).rounded(.up))
            cells[axis] = Int((maxs - mins[axis]) / sample + 1)
        }
        return (mins, cells)
    }

    /// Sets a face's lightmap coordinates from its projection.
    ///
    /// - Parameters:
    ///   - surface: The face, changed.
    ///   - mins: The lower corner of its texel bounds.
    ///   - vectors: The projection's two axes, in texels per unit.
    ///   - spot: Where its block sits on the page.
    private static func setLightmapCoordinates(
        _ surface: inout DrawSurface, mins: Vec3, vectors: [Vec3], spot: SIMD2<Int>
    ) {
        let size = Float(LightmapAllocator.size)
        for index in surface.verts.indices {
            let delta = surface.verts[index].xyz - mins
            let s = Float(Double(GeometryMath.dot(delta, vectors[0]) + Float(spot.x)) + 0.5)
            let t = Float(Double(GeometryMath.dot(delta, vectors[1]) + Float(spot.y)) + 0.5)
            surface.verts[index].lightmap = SIMD2(s / size, t / size)
        }
    }

    /// Sets a face's lightmap origin and world steps, which the light stage samples from.
    ///
    /// - Parameters:
    ///   - surface: The face, changed.
    ///   - mins: The lower corner of its texel bounds.
    ///   - vectors: The projection's two axes, in texels per unit.
    ///   - plane: The face's plane.
    ///   - axis: The plane's main axis.
    private static func setLightmapProjection(
        _ surface: inout DrawSurface, mins: Vec3, vectors: [Vec3], plane: GeometryPlane, axis: Int
    ) {
        // The compiler keeps the projection in the x87's double precision: in float 1065 origins of
        // `homes2evil.bsp` and 637 of `swamp1.bsp` are a float step off Ritual's.
        var origin = mins
        let offset = (GeometryMath.wideDot(mins, plane.normal) - Double(plane.distance)) / Double(plane.normal[axis])
        origin[axis] = Float(Double(origin[axis]) - offset)
        var vectors = vectors
        for index in 0..<2 {
            let (normalized, length) = GeometryMath.normalize(vectors[index])
            vectors[index] = normalized * Float(1.0 / Double(length))
            vectors[index][axis] -= GeometryMath.dot(vectors[index], plane.normal) / plane.normal[axis]
        }
        surface.lightmapOrigin = origin
        surface.lightmapVectors[0] = vectors[0]
        surface.lightmapVectors[1] = vectors[1]
        surface.lightmapVectors[2] = plane.normal
    }
}
