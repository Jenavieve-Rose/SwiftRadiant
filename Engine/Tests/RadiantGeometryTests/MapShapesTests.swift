// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

/// The shapes of whole maps (T3.5, T3.8).
@Suite("Map shapes")
struct MapShapesTests {
    /// Makes shapes for a map from nothing.
    ///
    /// - Parameter document: The map.
    /// - Returns: The shapes.
    private func shapes(of document: MapDocument) async -> MapShapes {
        var shapes = MapShapes()
        _ = await shapes.update(to: document, look: Self.look(of:))
        return shapes
    }

    /// Returns a box around an entity's origin.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The look.
    @Sendable private static func look(of entity: MapDocument.Entity) -> EntityLook {
        let place = entity.origin ?? .zero
        return EntityLook(box: MapBox(minimum: place - 8, maximum: place + 8))
    }

    /// Returns `true` if two versions of the shapes are the same all over; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - first: One version.
    ///   - second: The other.
    /// - Returns: `true` if every outline, owner and the order are equal.
    private func isSame(_ first: MapShapes, _ second: MapShapes) -> Bool {
        first.order == second.order && first.shapes.count == second.shapes.count
            && first.order.allSatisfy {
                first[$0]?.outline == second[$0]?.outline && first[$0]?.owner == second[$0]?.owner
            }
    }

    @Test("After an edit only the changed object is worked out, and the result is that of a new start")
    func edits() async throws {
        var document = MapDocument(dialect: ShapeSamples.dialect)
        let world = try #require(document.world?.id)
        let boxes = (0..<300).map { MapPoint(Double($0) * 64, 0, 0) }.map { ShapeSamples.box($0, $0 + 32) }
        let brushes = try document.add(boxes.map { .brush($0) }, to: world)
        let light = try document.addEntity(
            MapDocument.Entity(pairs: [.init(key: "classname", value: "light"), .init(key: "origin", value: "1 2 3")]))
        let original = document
        var shapes = await shapes(of: document)
        #expect(shapes.shapes.count == 301)
        #expect(await shapes.update(to: document, look: Self.look(of:)).isEmpty)

        try document.updatePrimitives([brushes[7]]) { primitive in
            guard case .brush(var brush) = primitive else { return }
            for index in brush.faces.indices { brush.faces[index].points = brush.faces[index].points.map { $0 + 8 } }
            primitive = .brush(brush)
        }
        #expect(await shapes.update(to: document, look: Self.look(of:)) == .init(changed: [brushes[7]]))
        try document.updateEntities([light]) { entity throws(MapEditError) in
            try entity.setValue("9 9 9", forKey: "origin")
        }
        #expect(await shapes.update(to: document, look: Self.look(of:)) == .init(changed: [light]))
        try document.remove([brushes[3]])
        #expect(
            await shapes.update(to: document, look: Self.look(of:))
                == .init(removed: [brushes[3]], hasOtherObjects: true))
        #expect(isSame(shapes, await self.shapes(of: document)))

        let undone = await shapes.update(to: original, look: Self.look(of:))
        #expect(Set(undone.changed) == [brushes[7], light, brushes[3]])
        #expect(isSame(shapes, await self.shapes(of: original)))
    }

    @Test(
        "Every map on this computer gets shapes, and nearly every brush is whole", .tags(.retailData),
        arguments: MapCorpus.found)
    func corpus(corpus: MapCorpus) async throws {
        let dialect =
            switch corpus {
            case .fakk2, .alice, .eliteForce2: GameProfile.fakk2.map
            case .quake3: GameProfile.quake3.map
            case .quake2: GameProfile.quake2.map
            case .quake: GameProfile.quake.map
            }
        var (total, broken) = (0, 0)
        for map in try corpus.maps() {
            let document = try MapDocument(bytes: map.bytes, file: map.name, dialect: dialect)
            let shapes = await shapes(of: document)
            for shape in shapes.shapes.values {
                guard case .brush(let brush) = shape.outline else { continue }
                total += 1
                if brush.problem != nil { broken += 1 }
                #expect(brush.problem == nil || brush.faces.isEmpty)
            }
        }
        #expect(broken * 200 <= total)
    }
}
