// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantCollision

/// D18 for the clip map: making the curved surfaces' colliders at once gives the clip map, bit for bit, and the
/// error of a bad patch, that making them one after another gives.
@Suite("Parallel clip map loading (D18)")
struct ParallelClipMapTests {
    @Test("The sample map's clip map is the same either way")
    func sampleMap() throws {
        let map = try BSPMap(bytes: ClipSampleMap().bytes, name: "maps/sample.bsp")
        let serial = try ClipMap(map: map, isParallel: false)
        let parallel = try ClipMap(map: map, isParallel: true)
        #expect(ClipMapParts(parallel) == ClipMapParts(serial))
        #expect(serial.patchCollides.count == 1)
    }

    @Test("Of several bad patches, the first in surface order fails the load, either way")
    func firstBadPatchWins() throws {
        let map = try BSPMap(bytes: ClipSampleMap().bytes, name: "maps/sample.bsp")
        let good = try #require(try ClipMap(map: map).patchSources.first)
        var even = good
        even.surface = 5
        even.width = 4
        even.points += good.points
        var empty = good
        empty.surface = 9
        empty.width = 0
        let loader = ClipMapLoader(map: map)
        let sources = [good, good, even, good, empty] + Array(repeating: good, count: 40)
        let failures = [false, true].map { isParallel in
            Result { () throws(MalformedDataError) in try loader.patchCollides(sources, isParallel: isParallel) }
        }
        guard case .failure(let error) = failures[0] else {
            Issue.record("the patches loaded")
            return
        }
        #expect(error.reason.contains("even sizes") && error.reason.hasSuffix("(surface 5)"), "\(error)")
        #expect(failures[1] == failures[0])
    }

    @Test(
        "Every retail map's clip map is the same either way, patch collides bit for bit", .tags(.retailData),
        RetailData.enabled)
    func retailMaps() throws {
        let files = try PatchDump.retailFiles()
        let maps = try PatchDump.fixture().keys.sorted().map { path in try PatchDump.map(path, in: files) }
        #expect(maps.count == 49)
        let clock = ContinuousClock()
        var built: [[ClipMap]] = [[], []]
        let times = try [false, true].enumerated().map { index, isParallel in
            try clock.measure {
                for map in maps { built[index].append(try ClipMap(map: map, isParallel: isParallel)) }
            }
        }
        for (serial, parallel) in zip(built[0], built[1]) {
            #expect(ClipMapParts(parallel) == ClipMapParts(serial), "\(serial.name)")
            let digests = { (clip: ClipMap) in
                clip.patchCollides.map(PatchDump.digests).map { [$0.planes, $0.facets] }
            }
            #expect(digests(parallel) == digests(serial), "\(serial.name)")
        }
        print("D18 timing: 49 retail clip maps built with serial patch collides \(times[0]), parallel \(times[1])")
    }
}

/// Every stored part of a ``ClipMap``, for comparing two.
struct ClipMapParts: Equatable {
    /// The scalars: name, checksum, counts and whether the map is vised.
    let header: [String]
    /// The materials.
    let shaders: [ClipShader]
    /// The planes.
    let planes: [ClipPlane]
    /// The nodes.
    let nodes: [ClipNode]
    /// The leafs.
    let leafs: [ClipLeaf]
    /// The leaf brushes, then the leaf surfaces, then the surfaces' patch numbers.
    let lists: [[Int]]
    /// The brush sides.
    let brushSides: [ClipBrushSide]
    /// The brushes.
    let brushes: [ClipBrush]
    /// The models, then the box's model.
    let models: [ClipModel]
    /// The visibility rows.
    let visibility: [UInt8]
    /// The patches' inputs.
    let patchSources: [ClipPatchSource]
    /// The patches' colliders.
    let patchCollides: [PatchCollide]

    /// Takes the parts of a clip map.
    ///
    /// - Parameter clip: The clip map.
    init(_ clip: ClipMap) {
        header = [
            clip.name, "\(clip.checksum)", "\(clip.clusterCount)", "\(clip.clusterBytes)", "\(clip.isVised)",
            "\(clip.areaCount)", "\(clip.largestPatchPlaneCount)", clip.entityString,
        ]
        shaders = clip.shaders
        planes = clip.planes
        nodes = clip.nodes
        leafs = clip.leafs
        lists = [clip.leafBrushes, clip.leafSurfaces, clip.surfacePatches]
        brushSides = clip.brushSides
        brushes = clip.brushes
        models = clip.models + [clip.boxModel]
        visibility = clip.visibility
        patchSources = clip.patchSources
        patchCollides = clip.patchCollides
    }
}
