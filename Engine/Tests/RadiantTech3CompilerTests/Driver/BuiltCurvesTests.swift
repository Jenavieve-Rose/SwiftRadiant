// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantBSP
import RadiantEditor
import RadiantEntities
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantTech3Compiler

/// Curves made with the editor's tools, and compiled (T5.8 and T5.11).
///
/// `PatchMakingTests` proves that a curve fills its brush. These tests prove that the compiler takes each point of it as
/// it is.
@MainActor
@Suite("Curves built with the tools")
struct BuiltCurvesTests {
    /// The tools of the map.
    private let tools = EditorTools(session: EditorSession(profile: .profile(for: .fakk2)))

    /// Adds boxes to the world and selects them.
    ///
    /// - Parameter boxes: The boxes.
    /// - Throws: An error when the map can't hold them.
    private func add(_ boxes: [MapBox]) throws {
        let world = try #require(tools.session.document.world?.id)
        var ids: [MapDocument.ObjectID] = []
        try tools.session.edit("Add") { document throws(MapEditError) in
            var face = MapDocument.Brush.filling(boxes[0], like: nil, format: document.format).faces[0]
            face.texture = "test/wall"
            ids = try document.add(
                boxes.map { .brush(.filling($0, like: face, format: document.format)) }, to: world)
        }
        tools.session.selection = Set(ids)
    }

    /// Makes a sealed room with a player start.
    ///
    /// - Parameter size: Its size inside, from the map's middle point.
    /// - Throws: An error when a tool doesn't do its work.
    private func makeRoom(_ size: MapPoint) throws {
        try add([MapBox(minimum: MapPoint(repeating: -16), maximum: size + MapPoint(repeating: 16))])
        #expect(tools.hollow(thickness: 16) == nil)
        let catalog = EntityCatalog([try BundledEntities.file(named: "fakk2")])
        tools.addEntity(try #require(catalog["info_player_start"]), at: [32, 32, 32], grid: 8)
    }

    /// Compiles the map as it would be saved.
    ///
    /// - Returns: The map as the game loads it.
    /// - Throws: An error when the map is broken or leaks.
    private func compile() async throws -> BSPMap {
        let source = try MapSource(bytes: tools.session.document.bytes, file: "curves.map")
        let result = try await MapCompiler.compile(
            document: source, shaders: try GeometryTestData.plainShaders(), file: "curves.map")
        return try BSPMap(bytes: result.bsp.bytes(), name: "curves")
    }

    /// Returns the points of the map's curves, rounded to a 64th so that they can be looked up.
    ///
    /// - Returns: Each curve's points.
    private func curves() -> [Set<SIMD3<Int>>] {
        tools.session.document.entities.flatMap(\.primitives).compactMap { primitive in
            guard case .patch(let patch) = primitive else { return nil }
            return Set(patch.shape.columns.joined().map { Self.key($0.position.x, $0.position.y, $0.position.z) })
        }
    }

    /// Returns the points of a compiled map's curves, rounded in the same way.
    ///
    /// - Parameter map: The compiled map.
    /// - Returns: Each curve's points.
    private func curves(of map: BSPMap) -> [Set<SIMD3<Int>>] {
        map.surfaces.filter { $0.kind == .patch }.map { surface in
            let points = map.drawVerts[surface.firstVertex..<(surface.firstVertex + surface.vertexCount)]
            return Set(points.map { Self.key(Double($0.position.x), Double($0.position.y), Double($0.position.z)) })
        }
    }

    /// Rounds a place to a 64th of a unit.
    ///
    /// - Parameters:
    ///   - x: The first coordinate.
    ///   - y: The second.
    ///   - z: The third.
    /// - Returns: The place in 64ths.
    private static func key(_ x: Double, _ y: Double, _ z: Double) -> SIMD3<Int> {
        SIMD3(Int((x * 64).rounded()), Int((y * 64).rounded()), Int((z * 64).rounded()))
    }

    @Test("The compiler builds every curve that the Patch menu makes, point for point")
    func everyCurve() async throws {
        try makeRoom([1_024, 1_024, 512])
        var place = MapPoint(64, 64, 64)
        for form in PatchForm.allCases {
            for axis in [nil, MapAxis.x, .y, .z] {
                // Sizes that don't divide evenly, each in a place of its own.
                try add([MapBox(minimum: place, maximum: place + MapPoint(96, 77, 100.5))])
                tools.makePatches(form, along: axis, points: [5, 3])
                switch place.z {
                case 64: tools.capPatches(.ends)
                case 224: tools.capPatches(.corners)
                default: #expect(tools.thickenPatches(by: 6, closesEdges: true) == nil)
                }
                place.x += 176
                if place.x > 900 { (place.x, place.y) = (64, place.y + 176) }
                if place.y > 300 { (place.y, place.z) = (64, place.z + 160) }
            }
        }
        let made = curves()
        #expect(made.count > 50)
        let compiled = curves(of: try await compile())
        #expect(compiled.count == made.count)
        #expect(Set(compiled) == Set(made))
    }

    @Test("A room with an arch, a bent pipe and a hollowed wall compiles without a leak")
    func room() async throws {
        try makeRoom([512, 256, 128])
        // A wall in the middle with a doorway, whose upper part is an arch.
        try add([
            MapBox(minimum: [256, 0, 0], maximum: [272, 64, 128]),
            MapBox(minimum: [256, 192, 0], maximum: [272, 256, 128]),
        ])
        #expect(tools.hollow(thickness: 4) == nil)
        try add([MapBox(minimum: [256, 64, 64], maximum: [272, 192, 128])])
        tools.makePatches(.halfCylinder, along: .x)
        tools.capPatches(.corners)
        #expect(tools.refusal == nil && tools.session.selection.count == 3)
        // A pipe that goes up from the floor, and is bent toward the wall.
        try add([MapBox(minimum: [96, 112, 0], maximum: [128, 144, 96])])
        tools.makePatches(.cylinder, along: nil)
        tools.tool = .bend
        tools.beginBend(.y, at: .flat(.front, [112, 96]))
        tools.drag(to: .flat(.front, [160, 48]))
        tools.release()
        #expect(tools.session.undoName == "Bend")
        #expect(tools.thickenPatches(by: 2, closesEdges: true) == nil)

        let made = curves()
        #expect(made.count == 3 + 4)
        let map = try await compile()
        #expect(Set(curves(of: map)) == Set(made))
        #expect(map.entities.contains("info_player_start"))
    }
}
