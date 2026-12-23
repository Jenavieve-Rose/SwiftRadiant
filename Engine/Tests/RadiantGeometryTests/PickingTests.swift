// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

/// What lies under the pointer (T3.6).
@Suite("Picking")
struct PickingTests {
    /// Random numbers that are the same on every run.
    private struct Dice: RandomNumberGenerator {
        /// The state.
        var state: UInt64 = 88_172_645_463_325_252

        /// Returns the next number (Marsaglia's xorshift).
        mutating func next() -> UInt64 {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return state
        }
    }

    /// Makes a map of a big box around a small one, and a point entity.
    ///
    /// - Returns: The map's shapes, and its objects from the outside in.
    /// - Throws: An error when an edit is refused.
    private func nested() async throws -> (shapes: MapShapes, objects: [MapDocument.ObjectID]) {
        var document = MapDocument(dialect: ShapeSamples.dialect)
        let world = try #require(document.world?.id)
        let brushes = [
            ShapeSamples.box([-256, -256, -256], [256, 256, 256]), ShapeSamples.box([-32, -32, -32], [32, 32, 32]),
        ]
        var objects = try document.add(brushes.map { .brush($0) }, to: world)
        objects += [try document.addEntity(MapDocument.Entity(pairs: [.init(key: "classname", value: "light")]))]
        var shapes = MapShapes()
        _ = await shapes.update(to: document) { _ in
            EntityLook(box: MapBox(minimum: [100, -8, -8], maximum: [116, 8, 8]))
        }
        return (shapes, objects)
    }

    @Test("A line meets the nearest first and doesn't see what it starts in")
    func order() async throws {
        let (shapes, objects) = try await nested()
        let outside = try #require(PickRay(origin: [1000, 0, 0], direction: [-2, 0, 0]))
        let picks = shapes.picks(along: outside)
        #expect(picks.map(\.id) == [objects[0], objects[2], objects[1]])
        #expect(picks.map(\.distance) == [744, 884, 968])
        #expect(picks[0].face == 2)
        let inside = try #require(PickRay(origin: [200, 0, 0], direction: [-1, 0, 0]))
        #expect(shapes.picks(along: inside).map(\.id) == [objects[2], objects[1]])
        #expect(shapes.picks(along: outside) { $0.id != objects[0] }.first?.id == objects[2])
        let away = try #require(PickRay(origin: [1000, 0, 0], direction: [1, 0, 0]))
        #expect(shapes.picks(along: away).isEmpty)
    }

    @Test("In a flat view a line under the pointer wins, then the smallest around it", arguments: FlatAxis.allCases)
    func flat(axis: FlatAxis) async throws {
        let (shapes, objects) = try await nested()
        #expect(shapes.picks(at: [0, 0], in: axis, reach: 4).map(\.id).suffix(2) == [objects[1], objects[0]])
        #expect(shapes.picks(at: [254, 20], in: axis, reach: 4).first?.id == objects[0])
        #expect(shapes.picks(at: [33, 0], in: axis, reach: 4).first?.id == objects[1])
        #expect(shapes.picks(at: [270, 0], in: axis, reach: 4).isEmpty)
    }

    @Test("In a flat view a wall is found by its line, and the face that looks at the viewer by its inside")
    func flatFaces() async throws {
        let (shapes, objects) = try await nested()
        let find = { (place: SIMD2<Double>, axis: FlatAxis) in
            shapes.face(of: objects[1], at: place, in: axis, reach: 4)
        }
        #expect(find([33, 0], .top) == 2 && find([-31, 5], .top) == 3 && find([0, 30], .top) == 4)
        #expect(find([10, 10], .top) == 0 && find([10, 10], .side) == 2 && find([10, 10], .front) == 5)
        #expect(find([50, 0], .top) == nil && shapes.face(of: objects[2], at: [108, 0], in: .top, reach: 4) == nil)
    }

    @Test("Picking finds what a search of every triangle finds", .tags(.retailData), MapSources.enabled)
    func exhaustive() async throws {
        let bytes = try #require(MapSources.bytes(at: "cemetery/cemetery.map"))
        let document = try MapDocument(bytes: bytes, file: "cemetery", dialect: GameProfile.fakk2.map)
        var shapes = MapShapes()
        _ = await shapes.update(to: document) { _ in EntityLook(box: .empty) }
        let box = shapes.box
        var dice = Dice()
        let rays = (0..<200).compactMap { _ -> PickRay? in
            let origin = MapPoint((0..<3).map { .random(in: box.minimum[$0]...box.maximum[$0], using: &dice) })
            return PickRay(origin: origin, direction: MapPoint((0..<3).map { _ in .random(in: -1...1, using: &dice) }))
        }
        let wrong = rays.filter { ray in
            let picks = Dictionary(uniqueKeysWithValues: shapes.picks(along: ray).map { ($0.id, $0.distance) })
            let expected = Self.search(shapes, along: ray)
            // A line through an edge can count on one side only.
            return picks.filter { $0.value - (expected[$0.key] ?? .infinity) > 0.01 }.count > 0
                || Set(picks.keys) != Set(expected.keys)
        }
        #expect(wrong.isEmpty)
        #expect(rays.contains { shapes.picks(along: $0).count > 3 })
    }

    /// Tests a line against every triangle of a map.
    ///
    /// - Parameters:
    ///   - shapes: The map's shapes.
    ///   - ray: The line.
    /// - Returns: The nearest hit on each object it hits from the front.
    private static func search(_ shapes: MapShapes, along ray: PickRay) -> [MapDocument.ObjectID: Double] {
        var hits: [MapDocument.ObjectID: Double] = [:]
        for shape in shapes.shapes.values {
            var triangles: [[MapPoint]] = []
            switch shape.outline {
            case .brush(let brush):
                for face in brush.faces where face.plane.normal.dot(ray.direction) < 0 {
                    triangles += (1..<(face.corners.count - 1)).map {
                        [face.corners[0], face.corners[$0], face.corners[$0 + 1]]
                    }
                }
            case .patch(let patch):
                let corners = patch.triangles.map { patch.vertices[$0].position }
                triangles = stride(from: 0, to: corners.count, by: 3).map { Array(corners[$0..<($0 + 3)]) }
            case .entity: break
            }
            hits[shape.id] = triangles.compactMap { ray.distance(toTriangle: $0[0], $0[1], $0[2]) }.min()
        }
        return hits
    }
}
