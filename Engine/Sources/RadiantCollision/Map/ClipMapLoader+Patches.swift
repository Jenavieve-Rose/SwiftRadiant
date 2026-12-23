// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CMod_LoadPatches, the reference's engine/qcommon/cm_load.c; CM_GeneratePatchCollide, cm_patch.c
import RadiantBSP
import RadiantFoundation

extension ClipMapLoader {
    /// Gathers the collision inputs of the map's curved surfaces (`CMod_LoadPatches`).
    ///
    /// Only patches collide; planar faces, triangle soups and flares get no entry. A patch whose shader has
    /// neither `CONTENTS_SOLID` nor a `MASK_CLIP` bit gets none either (``FAKKAssets/ContentFlags/patchCollision``).
    /// The colliders themselves are made from the sources by ``patchCollides(_:)``.
    ///
    /// - Parameter shaders: The materials.
    /// - Returns: For each surface, its index in the sources or -1, and the sources in surface order.
    /// - Throws: ``MalformedDataError`` when a patch's shader, size or vertices are out of range.
    func patches(shaders: [ClipShader]) throws(MalformedDataError) -> ([Int], [ClipPatchSource]) {
        var surfacePatches = [Int](repeating: -1, count: map.surfaces.count)
        var sources: [ClipPatchSource] = []
        for (index, surface) in map.surfaces.enumerated() where surface.kind == .patch {
            guard shaders.indices.contains(surface.shader) else {
                throw error(.surfaces, "CMod_LoadPatches: bad shaderNum \(surface.shader) (surface \(index))")
            }
            let shader = shaders[surface.shader]
            guard !shader.contentFlags.isDisjoint(with: .patchCollision) else { continue }
            surfacePatches[index] = sources.count
            sources.append(try patchSource(surface, index: index, shader: shader))
        }
        return (surfacePatches, sources)
    }

    /// Makes each patch's collider, in the sources' order (`CM_GeneratePatchCollide`, called by
    /// `CMod_LoadPatches` with the subdivisions as a `float`).
    ///
    /// Each collider depends only on its own source, so they are made at once when `isParallel` is set and
    /// gathered in the sources' order; the reference makes them one after another, and so does `isParallel` off.
    /// Either way the colliders are the same bit for bit, and a failure is the first failing source's, in order.
    ///
    /// - Parameters:
    ///   - sources: The patches' inputs.
    ///   - isParallel: Whether to make the colliders at once or one after another.
    /// - Returns: The colliders.
    /// - Throws: ``MalformedDataError`` with the reference's message when a patch needs more planes, facets or
    ///   winding points than the reference allows.
    func patchCollides(
        _ sources: [ClipPatchSource], isParallel: Bool = true
    ) throws(MalformedDataError) -> [PatchCollide] {
        let results = ParallelStage.mapNow(sources, isParallel: isParallel) { source in
            Result { () throws(EngineError) -> PatchCollide in
                try PatchCollide(
                    width: source.width, height: source.height, points: source.points,
                    subdivisions: Float(source.subdivisions))
            }
        }
        var collides: [PatchCollide] = []
        collides.reserveCapacity(sources.count)
        for (source, result) in zip(sources, results) {
            switch result {
            case .success(let collide): collides.append(collide)
            case .failure(let failure): throw error(.surfaces, "\(failure.message) (surface \(source.surface))")
            }
        }
        return collides
    }

    /// Reads one patch's size and control points.
    ///
    /// - Parameters:
    ///   - surface: The surface.
    ///   - index: Its number.
    ///   - shader: Its material.
    /// - Returns: The patch's inputs.
    /// - Throws: ``MalformedDataError`` when its size or vertices are out of range.
    private func patchSource(
        _ surface: BSPSurface, index: Int, shader: ClipShader
    ) throws(MalformedDataError) -> ClipPatchSource {
        let width = surface.patchWidth
        let height = surface.patchHeight
        let limit = Self.maximumPatchPoints
        guard width >= 1, height >= 1, width <= limit, height <= limit else {
            throw error(.surfaces, "CMod_LoadPatches: bad patch size \(width)x\(height) (surface \(index))")
        }
        let count = width * height
        guard count <= limit else { throw error(.surfaces, "ParseMesh: MAX_PATCH_VERTS (surface \(index))") }
        let first = surface.firstVertex
        guard first >= 0, first <= map.drawVerts.count - count else {
            throw error(.surfaces, "CMod_LoadPatches: vertices out of range (surface \(index))")
        }
        return ClipPatchSource(
            surface: index, shader: surface.shader, contents: shader.contentFlags,
            surfaceFlags: shader.surfaceFlags, width: width, height: height,
            subdivisions: max(shader.subdivisions, Self.minimumSubdivisions),
            points: map.drawVerts[first..<(first + count)].map(\.position))
    }
}
