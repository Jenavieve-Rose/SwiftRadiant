// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantTech3Compiler

/// C.3: a `BSPFile` writes bytes that `RadiantBSP` reads back, and a retail map written again is the same file.
@Suite("BSP writer (C.3)")
struct BSPWriterTests {
    /// A small map with something in every lump: one box room with one surface, one brush and one light.
    static func sampleFile() -> BSPFile {
        var file = BSPFile()
        file.shaders = [
            BSPShader(
                name: "textures/test/wall", surfaceFlags: SurfaceFlags(rawValue: 0x80),
                contentFlags: ContentFlags(rawValue: 1), subdivisions: 16)
        ]
        file.planes = [BSPPlane(normal: Vector3(0, 0, 1), distance: 8)]
        file.lightmaps = [UInt8](repeating: 7, count: BSPMap.lightmapPageBytes)
        file.surfaces = [
            BSPSurface(
                shader: 0, fog: -1, kind: .planar, firstVertex: 0, vertexCount: 3, firstIndex: 0, indexCount: 3,
                lightmap: 0, lightmapX: 1, lightmapY: 2, lightmapWidth: 4, lightmapHeight: 5,
                lightmapOrigin: Vector3(1, 2, 3), lightmapSVector: Vector3(1, 0, 0),
                lightmapTVector: Vector3(0, 1, 0), lightmapNormal: Vector3(0, 0, 1), patchWidth: 0,
                patchHeight: 0, subdivisions: 0)
        ]
        file.drawVerts = (0..<3).map { index in
            BSPDrawVertex(
                position: Vector3(Float(index), 0, 8), textureCoordinates: SIMD2(0.5, 0.25),
                lightmapCoordinates: SIMD2(0.125, 1), normal: Vector3(0, 0, 1), color: SIMD4(1, 2, 3, 255))
        }
        file.drawIndexes = [0, 1, 2]
        file.leafBrushes = [0]
        file.leafSurfaces = [0]
        file.leafs = [
            BSPLeaf(
                cluster: 0, area: 0, mins: SIMD3(-8, -8, -8), maxs: SIMD3(8, 8, 8), firstLeafSurface: 0,
                leafSurfaceCount: 1, firstLeafBrush: 0, leafBrushCount: 1)
        ]
        file.nodes = [
            BSPNode(plane: 0, children: SIMD2(-1, -1), mins: SIMD3(-8, -8, -8), maxs: SIMD3(8, 8, 8))
        ]
        file.brushSides = [BSPBrushSide(plane: 0, shader: 0)]
        file.brushes = [BSPBrush(firstSide: 0, sideCount: 1, shader: 0)]
        file.fogs = [BSPFog(shader: "textures/test/fog", brush: 0, visibleSide: 0)]
        file.models = [
            BSPModel(
                mins: Vector3(-8, -8, -8), maxs: Vector3(8, 8, 8), firstSurface: 0, surfaceCount: 1, firstBrush: 0,
                brushCount: 1)
        ]
        file.entities = "{\n\"classname\" \"worldspawn\"\n}\n"
        file.visibility = BSPVisibility(clusterCount: 1, clusterBytes: 1, bits: [1])
        file.lightGrid = [1, 2, 3, 4, 5]
        file.entLights = [
            BSPSphereLight(
                origin: Vector3(1, 2, 3), color: Vector3(1, 1, 0.5), intensity: 300, leaf: 0, needsTrace: true,
                isSpotLight: true, spotDirection: Vector3(0, 0, -1), spotRadiusByDistance: 0.5)
        ]
        file.entLightsVis = [1, 0, 0]
        file.lightDefs = [
            BSPLightDef(
                intensity: 100, angle: 45, lightmapResolution: 16, twoSided: true, linear: false,
                color: Vector3(1, 0.5, 0.25), falloff: 2, backsplashFraction: 0.5, backsplashDistance: 4,
                subdivide: 64, autosprite: true)
        ]
        return file
    }

    @Test("A hand-built file reads back with every lump equal")
    func roundTrip() throws {
        let file = Self.sampleFile()
        let map = try BSPMap(bytes: file.bytes(), name: "sample.bsp")
        #expect(map.shaders == file.shaders)
        #expect(map.planes == file.planes)
        #expect(map.lightmaps == file.lightmaps)
        #expect(map.surfaces == file.surfaces)
        #expect(map.drawVerts == file.drawVerts)
        #expect(map.drawIndexes == file.drawIndexes)
        #expect(map.leafBrushes == file.leafBrushes)
        #expect(map.leafSurfaces == file.leafSurfaces)
        #expect(map.leafs == file.leafs)
        #expect(map.nodes == file.nodes)
        #expect(map.brushSides == file.brushSides)
        #expect(map.brushes == file.brushes)
        #expect(map.fogs == file.fogs)
        #expect(map.models == file.models)
        #expect(map.entities == file.entities)
        #expect(map.visibility == file.visibility)
        #expect(map.lightGrid == file.lightGrid)
        #expect(map.entLights == file.entLights)
        #expect(map.entLightsVis == file.entLightsVis)
        #expect(map.lightDefs == file.lightDefs)
        #expect(BSPFile(map: map).bytes() == file.bytes())
    }

    @Test("Every lump starts on a multiple of four bytes, with its true length and zero padding")
    func padding() throws {
        var file = Self.sampleFile()
        file.lightGrid = [1, 2, 3, 4, 5]
        let bytes = file.bytes()
        let header = try BSPHeader(bytes: bytes, name: "sample.bsp")
        #expect(header.lumps[BSPLump.lightGrid.rawValue].length == 5)
        for (index, location) in header.lumps.enumerated() {
            #expect(location.offset % 4 == 0)
            let end = index + 1 < header.lumps.count ? header.lumps[index + 1].offset : bytes.count
            #expect(end == location.offset + (location.length + 3) / 4 * 4)
            #expect(bytes[(location.offset + location.length)..<end].allSatisfy { $0 == 0 })
        }
        #expect(header.lumps[BSPLump.shaders.rawValue].offset == BSPHeader.size)
        #expect(bytes.count == (header.lumps.last.map { $0.offset + (($0.length + 3) / 4 * 4) } ?? 0))
    }

    @Test("An empty file writes the 172-byte header, the world-less lumps and an entity terminator")
    func emptyFile() throws {
        let bytes = BSPFile().bytes()
        #expect(Array(bytes.prefix(4)) == Array("FAKK".utf8))
        let header = try BSPHeader(bytes: bytes, name: "empty.bsp")
        #expect(header.lumps[BSPLump.entities.rawValue].length == 1)
        #expect(header.lumps[BSPLump.visibility.rawValue].length == 0)
        #expect(bytes.count == BSPHeader.size + 4)
    }

    @Test("The checksum is the block checksum of the header with its field zero, as in Ritual's maps")
    func checksum() throws {
        var file = Self.sampleFile()
        let bytes = file.bytes()
        let header = Array(bytes[0..<BSPHeader.size])
        var zeroed = header
        zeroed.replaceSubrange(8..<12, with: [0, 0, 0, 0])
        #expect(try BSPHeader(bytes: bytes, name: "a.bsp").checksum == BlockChecksum.checksum(of: zeroed))
        file.shaders[0].subdivisions += 1
        #expect(Array(file.bytes()[8..<12]) == Array(bytes[8..<12]))
        file.shaders.append(file.shaders[0])
        #expect(Array(file.bytes()[8..<12]) != Array(bytes[8..<12]))
    }

    @Test("A name too long for its field is cut to leave a zero byte")
    func longName() throws {
        var file = Self.sampleFile()
        file.shaders[0].name = String(repeating: "a", count: 100)
        let map = try BSPMap(bytes: file.bytes(), name: "long.bsp")
        #expect(map.shaders[0].name == String(repeating: "a", count: 63))
    }
}

/// C.3: Ritual's retail maps survive reading and writing byte for byte.
@Suite("BSP writer on retail maps (C.3)", MapSources.enabled)
struct BSPWriterRetailTests {
    @Test("Reading a retail map and writing it gives the original bytes", arguments: MapSources.bspPaths)
    func identical(path: String) throws {
        let original = try #require(MapSources.bytes(at: path))
        let map = try BSPMap(bytes: original, name: path)
        let written = BSPFile(map: map).bytes()
        #expect(written.count == original.count)
        #expect(written == original)
    }

    @Test("The two oracle maps are among those found")
    func oracles() {
        #expect(MapSources.bspPaths.contains("swamp1.bsp"))
        #expect(MapSources.bspPaths.contains("homes2evil.bsp"))
    }
}
