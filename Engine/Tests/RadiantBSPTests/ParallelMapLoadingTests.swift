// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantBSP

/// D18 for maps: decoding a map's lumps at once gives the map, and the error of a bad one, that decoding them one
/// after another gives.
@Suite("Parallel map loading (D18)")
struct ParallelMapLoadingTests {
    /// The small map every lump of which holds one record.
    private let sample = BSPSampleMap()

    /// Decodes bytes both ways and returns the two outcomes.
    ///
    /// - Parameter bytes: A map file.
    /// - Returns: The serial outcome, then the concurrent one.
    private func bothWays(_ bytes: [UInt8]) async -> (BSPLumpResult<BSPMap>, BSPLumpResult<BSPMap>) {
        let serial = Result { () throws(MalformedDataError) in try BSPMap(bytes: bytes, name: BSPSampleMap.name) }
        let concurrent: BSPLumpResult<BSPMap>
        do {
            concurrent = .success(try await BSPMap(decodingConcurrently: bytes, name: BSPSampleMap.name))
        } catch {
            concurrent = .failure(error)
        }
        return (serial, concurrent)
    }

    @Test("The sample map decodes to the same map either way")
    func sampleMap() async throws {
        let (serial, concurrent) = await bothWays(sample.bytes)
        let map = try serial.get()
        #expect(BSPMap.isBitIdentical(try concurrent.get(), map))
        #expect(map.surfaces.count == 1 && map.leafs.count == 1)
    }

    @Test("Each fault alone fails in its own lump, either way", arguments: MapFault.allCases)
    func oneFault(fault: MapFault) async {
        let (serial, concurrent) = await bothWays(fault.apply(to: sample).bytes)
        #expect(serial.failure?.section == fault.lump.name, "\(String(describing: serial.failure))")
        #expect(concurrent == serial)
    }

    @Test(
        "A map with several faults fails with the first in the reference's order, either way",
        arguments: [
            // brush sides are checked before surfaces, though the surfaces are decoded first when serial
            ([MapFault.surfaceShader, .brushSidePlane], BSPLump.brushSides),
            // the leafs need the visibility, and fail with its error
            ([MapFault.nodePlane, .leafCluster, .visibilitySize], BSPLump.visibility),
            ([MapFault.modelBrush, .nodePlane, .leafBrush], BSPLump.leafBrushes),
            ([MapFault.brushSidePlane, .lightmapPage], BSPLump.lightmaps),
        ])
    func firstFaultWins(faults: [MapFault], first: BSPLump) async {
        let map = faults.reduce(sample) { map, fault in fault.apply(to: map) }
        let (serial, concurrent) = await bothWays(map.bytes)
        #expect(serial.failure?.section == first.name, "\(String(describing: serial.failure))")
        #expect(concurrent == serial)
    }

    @Test("Every retail map decodes to the same map either way", .tags(.retailData), RetailData.enabled)
    func retailMaps() async throws {
        let assets = try RetailAssets()
        let files = try assets.entries(withExtension: "bsp").map { entry in
            (entry.name, try assets.contents(of: entry))
        }
        #expect(files.count == 49)
        let clock = ContinuousClock()
        var serialMaps: [BSPMap] = []
        let serialTime = try clock.measure {
            for (name, bytes) in files { serialMaps.append(try BSPMap(bytes: bytes, name: name)) }
        }
        var lumpMaps: [BSPMap] = []
        let lumpStart = clock.now
        for (name, bytes) in files { lumpMaps.append(try await BSPMap(decodingConcurrently: bytes, name: name)) }
        let lumpTime = clock.now - lumpStart
        let mapStart = clock.now
        let mapResults = await ParallelStage.map(files, isParallel: true) { name, bytes in
            Result { () throws(MalformedDataError) in try BSPMap(bytes: bytes, name: name) }
        }
        let mapTime = clock.now - mapStart
        let mapsAtOnce = try mapResults.map { try $0.get() }
        // Compared as Booleans: a failed comparison of whole maps would print them.
        let lumpsMatch = zip(lumpMaps, serialMaps).allSatisfy(BSPMap.isBitIdentical)
        let mapsMatch = zip(mapsAtOnce, serialMaps).allSatisfy(BSPMap.isBitIdentical)
        #expect(lumpMaps.count == 49 && lumpsMatch)
        #expect(mapsAtOnce.count == 49 && mapsMatch)
        print(
            "D18 timing: 49 retail maps decoded serially \(serialTime), lumps at once \(lumpTime), "
                + "maps at once \(mapTime)")
    }
}

/// A fault put into the sample map, each in a different lump.
enum MapFault: CaseIterable, Sendable {
    /// The surface names shader 99.
    case surfaceShader
    /// The brush side names plane 99.
    case brushSidePlane
    /// The node names plane 99.
    case nodePlane
    /// The visibility lump has a byte more than its header says.
    case visibilitySize
    /// The leaf is in cluster 7 of 1.
    case leafCluster
    /// The submodel's brushes start at 99.
    case modelBrush
    /// The leaf brush is brush 99.
    case leafBrush
    /// The lightmaps lump is three bytes, not whole pages.
    case lightmapPage

    /// The lump whose check finds the fault.
    var lump: BSPLump {
        switch self {
        case .surfaceShader: .surfaces
        case .brushSidePlane: .brushSides
        case .nodePlane: .nodes
        case .visibilitySize: .visibility
        case .leafCluster: .leafs
        case .modelBrush: .models
        case .leafBrush: .leafBrushes
        case .lightmapPage: .lightmaps
        }
    }

    /// Returns a map with the fault put in.
    ///
    /// - Parameter map: The map.
    /// - Returns: The faulty map.
    func apply(to map: BSPSampleMap) -> BSPSampleMap {
        switch self {
        case .surfaceShader, .brushSidePlane, .nodePlane, .leafBrush: map.patching(lump, at: 0, to: 99)
        case .modelBrush: map.patching(.models, at: 32, to: 99)
        case .leafCluster: map.patching(.leafs, at: 0, to: 7)
        case .visibilitySize: map.set(.visibility, map.lumps[.visibility, default: []] + [0])
        case .lightmapPage: map.set(.lightmaps, [1, 2, 3])
        }
    }
}

extension Result {
    /// The error, or `nil` for a success.
    var failure: Failure? {
        guard case .failure(let error) = self else { return nil }
        return error
    }
}

extension BSPMap {
    /// Returns `true` if two maps hold the same records, their vertices' and planes' numbers bit for bit.
    ///
    /// `==` can't say: some retail vertices hold NaNs, which are never equal to themselves, and it takes −0 for
    /// +0. The other records' numbers are compared with `==`.
    ///
    /// - Parameters:
    ///   - lhs: A map.
    ///   - rhs: Another map.
    /// - Returns: `true` if every part is the same.
    static func isBitIdentical(_ lhs: BSPMap, _ rhs: BSPMap) -> Bool {
        let vertexBits = { (map: BSPMap) in
            map.drawVerts.flatMap { vertex in
                [
                    vertex.position.x, vertex.position.y, vertex.position.z, vertex.textureCoordinates.x,
                    vertex.textureCoordinates.y, vertex.lightmapCoordinates.x, vertex.lightmapCoordinates.y,
                    vertex.normal.x, vertex.normal.y, vertex.normal.z,
                ].map(\.bitPattern) + [vertex.color.x, vertex.color.y, vertex.color.z, vertex.color.w].map(UInt32.init)
            }
        }
        let planeBits = { (map: BSPMap) in
            map.planes.flatMap { [$0.normal.x, $0.normal.y, $0.normal.z, $0.distance].map(\.bitPattern) }
        }
        let parts = [
            vertexBits(lhs) == vertexBits(rhs), planeBits(lhs) == planeBits(rhs),
            lhs.name == rhs.name && lhs.checksum == rhs.checksum && lhs.entities == rhs.entities,
            lhs.shaders == rhs.shaders && lhs.surfaces == rhs.surfaces && lhs.fogs == rhs.fogs,
            lhs.lightmaps == rhs.lightmaps && lhs.lightGrid == rhs.lightGrid && lhs.entLightsVis == rhs.entLightsVis,
            lhs.drawIndexes == rhs.drawIndexes && lhs.leafBrushes == rhs.leafBrushes,
            lhs.leafSurfaces == rhs.leafSurfaces && lhs.leafs == rhs.leafs && lhs.nodes == rhs.nodes,
            lhs.brushSides == rhs.brushSides && lhs.brushes == rhs.brushes && lhs.models == rhs.models,
            lhs.visibility == rhs.visibility && lhs.entLights == rhs.entLights && lhs.lightDefs == rhs.lightDefs,
        ]
        return !parts.contains(false)
    }
}
