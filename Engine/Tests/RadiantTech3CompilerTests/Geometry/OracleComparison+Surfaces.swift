// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the TC.2 checks of the map compiler plan, against Ritual's own BSP files

import RadiantBSP
import RadiantFoundation

extension OracleComparison {
    /// The surfaces whose geometry is not Ritual's to the bit: shader name, fog, kind, patch size,
    /// subdivisions, vertex positions or indexes.
    var surfacesWithOtherGeometry: [Int] {
        guard oracle.surfaces.count == ours.surfaces.count else { return Array(ours.surfaces.indices) }
        return ours.surfaces.indices.filter { index in
            let (mine, theirs) = (ours.surfaces[index], oracle.surfaces[index])
            return Self.shaderName(ours, mine.shader) != Self.shaderName(oracle, theirs.shader)
                || mine.fog != theirs.fog || mine.kind != theirs.kind || mine.patchWidth != theirs.patchWidth
                || mine.patchHeight != theirs.patchHeight || mine.subdivisions != theirs.subdivisions
                || Self.vertices(ours, mine).map(\.position) != Self.vertices(oracle, theirs).map(\.position)
                || Self.indexes(ours, mine) != Self.indexes(oracle, theirs)
        }
    }

    /// The surfaces whose lightmap is not Ritual's to the bit: page, block, origin, vectors or any vertex's
    /// lightmap coordinates.
    ///
    /// The lightmap coordinates of a baked model's triangles, and of the surfaces given, are not compared:
    /// Ritual's compiler leaves them as whatever memory held (q3map sets a model's to zero).
    ///
    /// - Parameter unset: The surfaces whose lightmap coordinates Ritual's compiler never set.
    /// - Returns: The surfaces' indices.
    func surfacesWithOtherLightmaps(unset: Set<Int>) -> [Int] {
        guard oracle.surfaces.count == ours.surfaces.count else { return Array(ours.surfaces.indices) }
        return ours.surfaces.indices.filter { index in
            let (mine, theirs) = (ours.surfaces[index], oracle.surfaces[index])
            return mine.lightmap != theirs.lightmap || mine.lightmapX != theirs.lightmapX
                || mine.lightmapY != theirs.lightmapY || mine.lightmapWidth != theirs.lightmapWidth
                || mine.lightmapHeight != theirs.lightmapHeight || mine.lightmapOrigin != theirs.lightmapOrigin
                || mine.lightmapSVector != theirs.lightmapSVector || mine.lightmapTVector != theirs.lightmapTVector
                || mine.lightmapNormal != theirs.lightmapNormal
                || (mine.kind != .triangleSoup && !unset.contains(index)
                    && Self.vertices(ours, mine).map(\.lightmapCoordinates)
                        != Self.vertices(oracle, theirs).map(\.lightmapCoordinates))
        }
    }

    /// How many vertices have other texture coordinates, and how many another normal, than Ritual's.
    var vertexDrift: (st: Int, normal: Int) {
        guard oracle.surfaces.count == ours.surfaces.count else { return (.max, .max) }
        var (st, normal) = (0, 0)
        for index in ours.surfaces.indices {
            let mine = Self.vertices(ours, ours.surfaces[index])
            let theirs = Self.vertices(oracle, oracle.surfaces[index])
            for (a, b) in zip(mine, theirs) {
                if a.textureCoordinates != b.textureCoordinates { st += 1 }
                if a.normal != b.normal { normal += 1 }
            }
        }
        return (st, normal)
    }

    /// The leafs whose surface lists differ from Ritual's.
    var leafsWithOtherSurfaces: [Int] {
        ours.leafs.indices.filter { index in
            guard index < oracle.leafs.count else { return true }
            let (mine, theirs) = (ours.leafs[index], oracle.leafs[index])
            let myList = ours.leafSurfaces[mine.firstLeafSurface..<(mine.firstLeafSurface + mine.leafSurfaceCount)]
            let theirList = oracle.leafSurfaces[
                theirs.firstLeafSurface..<(theirs.firstLeafSurface + theirs.leafSurfaceCount)]
            return myList != theirList
        }
    }

    /// A shader record's name, or empty when out of range.
    ///
    /// - Parameters:
    ///   - map: The map.
    ///   - shader: The record's number.
    /// - Returns: The name.
    private static func shaderName(_ map: BSPMap, _ shader: Int) -> String {
        map.shaders.indices.contains(shader) ? map.shaders[shader].name : ""
    }

    /// A surface's vertices.
    ///
    /// - Parameters:
    ///   - map: The map.
    ///   - surface: The surface.
    /// - Returns: The vertices, or none when out of range.
    private static func vertices(_ map: BSPMap, _ surface: BSPSurface) -> ArraySlice<BSPDrawVertex> {
        let range = surface.firstVertex..<(surface.firstVertex + surface.vertexCount)
        return map.drawVerts.indices.contains(range.upperBound - 1) ? map.drawVerts[range] : []
    }

    /// A surface's indexes.
    ///
    /// - Parameters:
    ///   - map: The map.
    ///   - surface: The surface.
    /// - Returns: The indexes, or none when out of range.
    private static func indexes(_ map: BSPMap, _ surface: BSPSurface) -> ArraySlice<Int> {
        let range = surface.firstIndex..<(surface.firstIndex + surface.indexCount)
        return map.drawIndexes.indices.contains(range.upperBound - 1) ? map.drawIndexes[range] : []
    }
}
