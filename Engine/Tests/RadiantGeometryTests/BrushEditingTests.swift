// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

/// Changing and cutting brushes (4.1a, T4.5).
@Suite("Brush editing")
struct BrushEditingTests {
    /// How Quake reads a map.
    private static let quake = GameProfile.quake.map

    /// Some changes of every kind.
    private static let changes: [MapTransform] = [
        .move(by: [8, -16, 24]), .turn(.z, degrees: 90, about: [32, 32, 0]), .turn(.x, degrees: 15, about: .zero),
        .turn(.z, degrees: 37.5, about: [7, 9, 0]), .scale(by: [2, 0.5, 1.25], about: .zero),
        .shear(.x, along: .z, by: 0.25, about: .zero), .flip(.y, about: [0, 16, 0]),
    ]

    /// Returns `true` if two sets of corners are the same points; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - first: Some corners.
    ///   - second: Other corners.
    ///   - tolerance: The largest distance between two that count as one.
    /// - Returns: `true` if each has its partner.
    private func isSame(_ first: [MapPoint], _ second: [MapPoint], within tolerance: Double) -> Bool {
        first.count == second.count
            && first.allSatisfy { corner in second.contains { ($0 - corner).length <= tolerance } }
    }

    @Test("Every change moves every corner of every face, and the faces still look outward", arguments: changes)
    func shapes(change: MapTransform) throws {
        let brush = ShapeSamples.box([0, 0, 0], [64, 32, 128])
        let before = BrushShape(brush, dialect: ShapeSamples.dialect)
        let changed = try #require(
            brush.transformed(by: change, dialect: ShapeSamples.dialect, locksTextures: false))
        let after = BrushShape(changed, dialect: ShapeSamples.dialect)
        #expect(after.problem == nil)
        #expect(after.faces.count == 6)
        for (old, new) in zip(before.faces, after.faces) {
            #expect(isSame(old.corners.map { change($0) }, new.corners, within: 1e-4))
        }
    }

    @Test("A move by whole units keeps the points the file had")
    func pointsStay() throws {
        let brush = ShapeSamples.box([0, 0, 0], [64, 32, 128])
        let moved = try #require(
            brush.transformed(by: .move(by: [8, 8, 8]), dialect: ShapeSamples.dialect, locksTextures: true))
        #expect(moved.faces.map(\.points) == brush.faces.map { $0.points.map { $0 + 8 } })
    }

    @Test("A change that would leave nothing isn't made")
    func refusals() {
        let brush = ShapeSamples.box([0, 0, 0], [64, 64, 64])
        let flat = MapTransform.scale(by: [1, 1, 0], about: .zero)
        #expect(brush.transformed(by: flat, dialect: ShapeSamples.dialect, locksTextures: false) == nil)
        // The top, pushed to the bottom and through it.
        #expect(brush.movingFaces([0], by: [0, 0, -63], dialect: ShapeSamples.dialect, locksTextures: false) != nil)
        #expect(brush.movingFaces([0], by: [0, 0, -64], dialect: ShapeSamples.dialect, locksTextures: false) == nil)
        #expect(brush.movingFaces([0], by: [0, 0, -80], dialect: ShapeSamples.dialect, locksTextures: false) == nil)
    }

    @Test("Moving one wall resizes the brush and leaves the other walls alone")
    func movingFaces() throws {
        let brush = ShapeSamples.box([0, 0, 0], [64, 64, 64])
        let taller = try #require(
            brush.movingFaces([0], by: [0, 0, 32], dialect: ShapeSamples.dialect, locksTextures: true))
        #expect(
            BrushShape(taller, dialect: ShapeSamples.dialect).box == MapBox(minimum: .zero, maximum: [64, 64, 96]))
        #expect(taller.faces.dropFirst() == brush.faces.dropFirst())
    }

    @Test("A cut gives two brushes that share the new wall and fill the old one")
    func cut() throws {
        let brush = ShapeSamples.box([0, 0, 0], [64, 64, 64])
        let plane = MapPlanePoints([0, 0, 64], [0, 64, 64], [64, 64, 0])
        let halves = try #require(brush.cut(by: plane, dialect: ShapeSamples.dialect))
        let shapes = try [#require(halves.front), #require(halves.back)].map {
            BrushShape($0, dialect: ShapeSamples.dialect)
        }
        for shape in shapes {
            #expect(shape.problem == nil)
            #expect(shape.unusedFaces.isEmpty)
            #expect(shape.faces.count == 5)
        }
        let walls = shapes.compactMap(\.faces.last)
        #expect(isSame(walls[0].corners, walls[1].corners, within: 1e-9))
        #expect(walls[0].plane.normal == -walls[1].plane.normal)
    }

    @Test("A cut that misses the brush leaves it whole on its side")
    func cutBeside() throws {
        let brush = ShapeSamples.box([0, 0, 0], [64, 64, 64])
        for height in [64.0, 100, 0, -20] {
            let plane = MapPlanePoints([0, 64, height], [64, 64, height], [64, 0, height])
            let halves = try #require(brush.cut(by: plane, dialect: ShapeSamples.dialect))
            let whole = height >= 64 ? halves.back : halves.front
            #expect(whole?.faces == brush.faces)
            #expect((height >= 64 ? halves.front : halves.back) == nil)
        }
    }

    @Test("In Quake and Quake II every wall a change makes has whole points close to where it belongs")
    func wholeCorners() throws {
        #expect(GameProfile.quake2.map.hasWholePoints && Self.quake.hasWholePoints)
        #expect(!GameProfile.quake3.map.hasWholePoints && !GameProfile.fakk2.map.hasWholePoints)
        let brush = ShapeSamples.box([0, 0, 0], [128, 96, 64])
        for degrees in stride(from: 5.0, to: 360, by: 5) {
            for axis in MapAxis.allCases {
                let turn = MapTransform.turn(axis, degrees: degrees, about: [64, 48, 32])
                let turned = try #require(brush.transformed(by: turn, dialect: Self.quake, locksTextures: false))
                for face in turned.faces {
                    for point in [face.points.first, face.points.second, face.points.third] {
                        #expect(point.isWhole)
                    }
                }
                let shape = BrushShape(turned, dialect: Self.quake)
                let exact = BrushShape(brush, dialect: Self.quake)
                for (old, new) in zip(exact.faces, shape.faces) {
                    let error = old.corners.map { abs(new.plane.height(of: turn($0))) }.max() ?? .infinity
                    #expect(error < 0.5, "\(axis) \(degrees): \(error)")
                }
            }
        }
        let plane = MapPlanePoints([0, 0, 10.4], [0, 96, 10.4], [128, 96, 40.7])
        let halves = try #require(brush.cut(by: plane, dialect: Self.quake))
        let wall = try #require(halves.front?.faces.last?.points)
        #expect(wall.first.isWhole && wall.second.isWhole && wall.third.isWhole)
    }

    @Test(
        "Real brushes turned in Quake and Quake II have whole points near their walls", .tags(.retailData),
        arguments: MapCorpus.found.filter { $0 == .quake || $0 == .quake2 })
    func wholeCornersOfRealBrushes(corpus: MapCorpus) async throws {
        let dialect = corpus == .quake ? GameProfile.quake.map : GameProfile.quake2.map
        let turn = MapTransform.turn(.z, degrees: 30, about: [8, 8, 0])
        // Every twentieth map, and every eighth brush of it, in parallel.
        let maps = try corpus.maps().enumerated().filter { $0.offset % 20 == 0 }.map(\.element)
        let errors = try await withThrowingTaskGroup(of: [Double].self) { group in
            for map in maps {
                group.addTask { try Self.errors(in: map, turned: turn, dialect: dialect) }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }.sorted()
        try #require(!errors.isEmpty)
        let refused = errors.count { $0 == .infinity }
        let middle = errors[errors.count / 2]
        let high = errors[errors.count * 99 / 100]
        print("T4.5 \(corpus): \(errors.count) brushes, \(refused) refused, middle \(middle), 99% below \(high)")
        #expect(refused * 500 <= errors.count)
        #expect(high < 0.5)
    }

    /// Turns some of a map's brushes and measures how far their walls are from where they belong.
    ///
    /// - Parameters:
    ///   - map: The map.
    ///   - turn: The turn.
    ///   - dialect: How the game reads the map.
    /// - Returns: For each brush the largest distance of a corner from its new wall, or infinity when it can't turn.
    /// - Throws: An error when the map can't be read.
    private static func errors(
        in map: MapCorpus.Map, turned turn: MapTransform, dialect: MapDialect
    ) throws -> [Double] {
        let document = try MapDocument(bytes: map.bytes, file: map.name, dialect: dialect)
        var errors: [Double] = []
        for (number, primitive) in document.entities.flatMap(\.primitives).enumerated() where number % 8 == 0 {
            guard case .brush(let brush) = primitive else { continue }
            let before = BrushShape(brush, dialect: dialect)
            guard before.problem == nil else { continue }
            guard let turned = brush.transformed(by: turn, dialect: dialect, locksTextures: true) else {
                errors.append(.infinity)
                continue
            }
            var error = 0.0
            #expect(turned.faces.allSatisfy { $0.points.isWhole })
            let planes = turned.faces.compactMap { FacePlane($0.points, snaps: dialect.snapsPlanes) }
            for face in before.faces {
                let corners = face.corners.map { turn($0) }
                let normal = turn.turned(face.plane.normal)
                let distances = planes.filter { $0.normal.dot(normal) > 0.5 }.map { plane in
                    corners.map { abs(plane.height(of: $0)) }.max() ?? 0
                }
                error = max(error, distances.min() ?? .infinity)
            }
            errors.append(error)
        }
        return errors
    }

    @Test("A face that adds nothing is left out when it can't have whole points, so it can't cut into the brush")
    func leftoverFaces() throws {
        var brush = ShapeSamples.box([1072, -168, -208], [1088, -157, -192])
        // It only touches an edge, and its points are far away, as Quake II's own maps have them.
        brush.faces.append(ShapeSamples.face([256, 648, -16], [0, 904, 0], [256, 648, 16]))
        let before = BrushShape(brush, dialect: Self.quake)
        try #require(before.unusedFaces == [6])
        let turn = MapTransform.turn(.z, degrees: 30, about: [8, 8, 0])
        let turned = try #require(brush.transformed(by: turn, dialect: Self.quake, locksTextures: true))
        #expect(turned.faces.count == 6)
        let moved = try #require(brush.transformed(by: .move(by: [8, 8, 8]), dialect: Self.quake, locksTextures: true))
        #expect(moved.faces.count == 7)
    }

    @Test("A flipped patch still looks outward, and every point keeps its place on the picture")
    func patches() throws {
        let rows: [[MapPoint]] = (0..<3).map { row in (0..<3).map { [Double($0) * 32, Double(row) * 32, 0] } }
        let patch = MapDocument.Patch(shape: ShapeSamples.patch(rows: rows))
        let before = PatchShape(patch.shape)
        for change in [MapTransform.flip(.x, about: .zero), .turn(.z, degrees: 90, about: .zero)] {
            let changed = patch.transformed(by: change)
            let after = PatchShape(changed.shape)
            #expect(after.vertices.allSatisfy { ($0.normal - before.vertices[0].normal).length < 1e-6 })
            for vertex in before.vertices {
                #expect(
                    after.vertices.contains {
                        $0.position == change(vertex.position) && $0.textureCoordinate == vertex.textureCoordinate
                    })
            }
        }
    }
}
