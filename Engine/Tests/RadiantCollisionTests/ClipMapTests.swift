// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantBSP
import RadiantFoundation
import Testing

@testable import RadiantCollision

/// The clip map's loading and point, box and visibility queries on a small built map.
@Suite("Clip map")
struct ClipMapTests {
    /// The sample map's clip map.
    let clip: ClipMap

    init() throws { clip = try ClipSampleMap().clipMap() }

    @Test("Loading appends the box hull after the map's planes, sides, brushes and leaf brushes")
    func boxHull() throws {
        #expect(clip.planes.count == 13 + ClipBox.planeCount)
        #expect(clip.boxFirstPlane == 13)
        #expect(clip.brushSides.count == 12 + ClipBox.sideCount)
        #expect(clip.boxBrush == 2)
        #expect(clip.brushes[2].contents == .boundingBox)
        #expect(clip.boxModel.leaf.firstLeafBrush == 1)
        #expect(clip.leafBrushes[1] == clip.boxBrush)
        #expect(try clip.model(.box) == clip.boxModel)
        let box = ClipBox(mins: [-1, -2, -3], maxs: [4, 5, 6], contents: .solid)
        // sides face +x, −x, +y, −y, +z, −z
        #expect(box.sidePlane(0).distance == 4 && box.sidePlane(0).normal == [1, 0, 0])
        #expect(box.sidePlane(1).distance == 1 && box.sidePlane(1).normal == [-1, 0, 0])
        #expect(box.sidePlane(4).distance == 6 && box.sidePlane(5).distance == 3)
        #expect(box.plane(2).distance == -1 && box.plane(3).distance == 1)
    }

    @Test("Brushes take their bounds from their first six sides; submodels grow by one unit")
    func bounds() throws {
        #expect(clip.brushes[0].mins == [8, -8, -8] && clip.brushes[0].maxs == [24, 8, 8])
        #expect(clip.brushes[1].contents == .water)
        let bounds = try clip.modelBounds(try clip.inlineModel(1))
        #expect(bounds.mins == [-25, -9, -9] && bounds.maxs == [-7, 9, 9])
        #expect(clip.leafBrushes[clip.models[1].leaf.firstLeafBrush] == 1)
        #expect(throws: EngineError.self) { try clip.inlineModel(2) }
        #expect(throws: EngineError.self) { try clip.model(ClipModelHandle(rawValue: 500)) }
    }

    @Test("Only patches whose shader collides keep a source, with subdivisions at least 16")
    func patchSources() {
        #expect(clip.surfacePatches == [0, -1])
        let source = clip.patchSources.first
        #expect(clip.patchSources.count == 1)
        #expect(source?.surface == 0 && source?.width == 3 && source?.height == 3)
        #expect(source?.subdivisions == 16 && source?.contents == .solid)
        #expect(source?.points.count == 9 && source?.points.last == [16, 16, 0])
    }

    @Test("A point goes down the front of a plane it lies on")
    func pointLeafs() {
        #expect(clip.pointLeaf([10, 0, 0]) == 1)
        #expect(clip.pointLeaf([-10, 0, 0]) == 0)
        #expect(clip.pointLeaf([0, 0, 0]) == 1)
        #expect(clip.areaForPoint([-10, 0, 0]) == 0)
    }

    @Test("Point contents count a point on a brush's face as inside")
    func pointContents() throws {
        #expect(try clip.pointContents([16, 0, 0]) == .solid)
        #expect(try clip.pointContents([8, 8, 8]) == .solid)
        #expect(try clip.pointContents([30, 0, 0]).isEmpty)
        #expect(try clip.pointContents([-16, 0, 0]).isEmpty)
        #expect(try clip.pointContents([-16, 0, 0], model: try clip.inlineModel(1)) == .water)
        let box = ClipBox(mins: [-4, -4, -4], maxs: [4, 4, 4], contents: .solid)
        #expect(try clip.pointContents([0, 0, 4], model: .box, box: box) == .solid)
        #expect(try clip.pointContents([0, 0, 5], model: .box, box: box).isEmpty)
    }

    @Test("Transformed point contents move the point into the model's frame and turn it")
    func transformedContents() throws {
        let model = try clip.inlineModel(1)
        let moved = try clip.transformedPointContents([84, 0, 0], model: model, origin: [100, 0, 0], angles: .zero)
        #expect(moved == .water)
        let turned = try clip.transformedPointContents(
            [116, 0, 0], model: model, origin: [100, 0, 0], angles: [0, 180, 0])
        #expect(turned == .water)
        let box = ClipBox(mins: [-4, -4, -4], maxs: [4, 4, 4], contents: .solid)
        let unturned = try clip.transformedPointContents(
            [106, 0, 0], model: .box, origin: [100, 0, 0], angles: [0, 90, 0], box: box)
        #expect(unturned.isEmpty)
    }

    @Test("Box leafs come front first, and the last leaf with a cluster is kept past the limit")
    func boxLeafs() {
        var list: [Int] = []
        let both = clip.boxLeafs(mins: [-4, -4, -4], maxs: [4, 4, 4], limit: 8, into: &list)
        #expect(list == [1, 0] && both == ClipLeafListing(lastLeaf: 0, overflowed: false))
        let full = clip.boxLeafs(mins: [-4, -4, -4], maxs: [4, 4, 4], limit: 1, into: &list)
        #expect(list == [1] && full == ClipLeafListing(lastLeaf: 0, overflowed: true))
    }

    @Test("Box brushes skip brushes that only touch the box")
    func boxBrushes() {
        var marks = ClipVisitMarks(map: clip)
        var list: [Int] = []
        #expect(!clip.boxBrushes(mins: [0, 0, 0], maxs: [10, 1, 1], limit: 4, marks: &marks, into: &list))
        #expect(list == [0])
        #expect(!clip.boxBrushes(mins: [0, 0, 0], maxs: [8, 1, 1], limit: 4, marks: &marks, into: &list))
        #expect(list.isEmpty)
        #expect(clip.boxBrushes(mins: [0, 0, 0], maxs: [10, 1, 1], limit: 0, marks: &marks, into: &list))
    }

    @Test("Visit marks pass each brush once per query")
    func visitMarks() {
        var marks = ClipVisitMarks(map: clip)
        marks.beginQuery()
        #expect(marks.visitBrush(0) && !marks.visitBrush(0) && marks.visitPatch(0) && !marks.visitPatch(0))
        marks.beginQuery()
        #expect(marks.visitBrush(0) && marks.visitPatch(0))
    }

    @Test("Box on plane side sorts boxes against slanted planes")
    func boxOnPlaneSide() {
        let plane = ClipPlane(normal: [0.6, -0.8, 0], distance: 0)
        #expect(plane.signBits == 2 && plane.type == 3)
        #expect(ClipMap.boxOnPlaneSide(mins: [4, -4, -1], maxs: [5, -3, 1], plane: plane) == 1)
        #expect(ClipMap.boxOnPlaneSide(mins: [-5, 3, -1], maxs: [-4, 4, 1], plane: plane) == 2)
        #expect(ClipMap.boxOnPlaneSide(mins: [-1, -1, -1], maxs: [1, 1, 1], plane: plane) == 3)
    }

    @Test("Leafs see each other when their clusters do and their areas are joined")
    func visibility() throws {
        #expect(Array(clip.clusterVisibility(0)) == [0b01])
        #expect(Array(clip.clusterVisibility(-1)) == [0b01])
        var areas = AreaPortals(map: clip)
        #expect(try !clip.leafInPVS(0, 1, areas: areas))
        #expect(try !clip.leafInPVS(1, 0, areas: areas))
        #expect(try clip.leafInPVS(1, 0, areas: areas, ignoringAreas: true))
        try areas.adjust(0, 1, open: true)
        #expect(try clip.leafInPVS(1, 0, areas: areas))
        #expect(try clip.inPVS([10, 0, 0], [-10, 0, 0], areas: areas))
        #expect(try !clip.inPVS([-10, 0, 0], [10, 0, 0], areas: areas))
    }

    @Test("A map without visibility has one row of ones for its clusters")
    func unvised() throws {
        let unvised = try ClipSampleMap().unvised.clipMap()
        #expect(!unvised.isVised && unvised.clusterCount == 0 && unvised.clusterBytes == 0)
        #expect(unvised.clusterVisibility(0).isEmpty && unvised.visibilityRows == nil)
        #expect(try unvised.leafInPVS(1, 0, areas: AreaPortals(map: unvised), ignoringAreas: true) == false)
    }
}
