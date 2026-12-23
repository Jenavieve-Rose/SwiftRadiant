// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: DrawSurfaceForMesh, GrowGroup_r and PatchMapDrawSurfs, id's q3map/patch.c

import RadiantFoundation

extension GeometryCompile {
    /// The surfaces of an entity's patches, each knowing the bounds of the patches it touches
    /// (`PatchMapDrawSurfs`).
    ///
    /// Which patches share a vertex is worked out a row at a time in parallel.
    ///
    /// - Parameter entity: The entity's number.
    /// - Returns: The surfaces in list order.
    func patchSurfaces(entity: Int) -> [DrawSurface] {
        let patches = entities[entity].patches
        guard !patches.isEmpty else { return [] }
        let rows = ParallelStage.mapNow(Array(patches.indices), isParallel: options.isParallel) { row in
            patches.indices.map { column in
                column == row || Self.patchesTouch(patches[min(row, column)].mesh, patches[max(row, column)].mesh)
            }
        }
        var surfaces: [DrawSurface] = []
        for index in patches.indices {
            var group = [Bool](repeating: false, count: patches.count)
            var stack = [index]
            while let next = stack.popLast() {
                guard !group[next] else { continue }
                group[next] = true
                stack += patches.indices.reversed().filter { rows[next][$0] && !group[$0] }
            }
            var bounds = Bounds()
            for member in patches.indices where group[member] {
                for vertex in patches[member].mesh.verts { bounds.add(vertex.xyz) }
            }
            var surface = Self.surface(for: patches[index].mesh, shader: patches[index].shader)
            surface.lightmapVectors[0] = bounds.mins
            surface.lightmapVectors[1] = bounds.maxs
            let subdivisions = shaders[patches[index].shader].faceSubdivisions
            surface.subdivisions = subdivisions == 0 ? Self.defaultPatchSubdivisions : subdivisions
            surfaces.append(surface)
        }
        return surfaces
    }

    /// The subdivisions Ritual's compiler gives a patch without its own: all 75 such patches of
    /// `homes2evil.bsp` have 4.
    static let defaultPatchSubdivisions: Float = 4

    /// Whether some vertex of one patch lies within a unit of a vertex of another (the test in
    /// `PatchMapDrawSurfs`, the later patch's vertices outside).
    ///
    /// - Parameters:
    ///   - check: The earlier patch's mesh.
    ///   - scan: The later patch's mesh.
    /// - Returns: Whether they touch.
    private static func patchesTouch(_ check: Mesh, _ scan: Mesh) -> Bool {
        scan.verts.contains { first in
            check.verts.contains { second in
                abs(first.xyz.x - second.xyz.x) < 1 && abs(first.xyz.y - second.xyz.y) < 1
                    && abs(first.xyz.z - second.xyz.z) < 1
            }
        }
    }

    /// A surface for a patch, its normals taken from the mesh put on its curve (`DrawSurfaceForMesh`).
    ///
    /// - Parameters:
    ///   - mesh: The control mesh.
    ///   - shader: The shader's index.
    /// - Returns: The surface.
    static func surface(for mesh: Mesh, shader: Int) -> DrawSurface {
        var curved = mesh
        curved.putOnCurve()
        curved.makeNormals()
        var verts = mesh.verts
        for index in verts.indices { verts[index].normal = curved.verts[index].normal }
        return DrawSurface(kind: .patch(width: mesh.width, height: mesh.height), shader: shader, verts: verts)
    }
}
