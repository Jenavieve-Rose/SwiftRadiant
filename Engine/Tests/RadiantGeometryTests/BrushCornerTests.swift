// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

/// A brush's corners and edges, and moving them (5.1a, T5.7).
@Suite("Brush corners")
struct BrushCornerTests {
    /// A box of 64 units, from the origin.
    private static let box = ShapeSamples.box(.zero, [64, 64, 64])

    /// Moves corners of a brush.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - places: The corners to move.
    ///   - offset: How far.
    ///   - dialect: How the game reads the numbers.
    ///   - locks: Whether textures are locked.
    /// - Returns: The new brush, or `nil` when it was refused.
    /// - Throws: An error when the brush has no corners, or none at one of the places.
    private func moving(
        _ brush: MapDocument.Brush, _ places: [MapPoint], by offset: MapPoint,
        dialect: MapDialect = ShapeSamples.dialect, locks: Bool = false
    ) throws -> CornerChange? {
        let corners = try #require(BrushCorners(brush, dialect: dialect))
        let moved = try places.map { place in
            try #require(corners.points.firstIndex { ($0 - place).length < 0.01 })
        }
        return brush.movingCorners(Set(moved), of: corners, by: offset, dialect: dialect, locksTextures: locks)
    }

    /// Returns the corners of a brush in a fixed order.
    ///
    /// - Parameter brush: The brush.
    /// - Returns: The corners, whole.
    private func places(_ brush: MapDocument.Brush) -> Set<MapPoint> {
        Set(BrushCorners(brush, dialect: ShapeSamples.dialect)?.points.map { $0.tidied(parts: 1000) } ?? [])
    }

    @Test("A box has 8 corners and 12 edges")
    func box() throws {
        let corners = try #require(BrushCorners(Self.box, dialect: ShapeSamples.dialect))
        #expect(Set(corners.points) == Set(MapBox(minimum: .zero, maximum: [64, 64, 64]).corners))
        #expect(corners.edges.count == 12)
        for edge in corners.edges { #expect((corners.points[edge.first] - corners.points[edge.second]).length == 64) }
    }

    @Test("A broken brush has no corners to show")
    func broken() {
        #expect(BrushCorners(MapDocument.Brush(faces: Array(Self.box.faces.prefix(4))), dialect: .everything) == nil)
    }

    @Test("A corner pulled out splits the walls that no longer lie flat, and leaves the others as they were")
    func pullCorner() throws {
        let change = try #require(try moving(Self.box, [[64, 64, 64]], by: [16, 16, 16]))
        let shape = BrushShape(change.brush, dialect: ShapeSamples.dialect)
        #expect(shape.problem == nil && shape.unusedFaces.isEmpty)
        #expect(places(change.brush).contains([80, 80, 80]) && places(change.brush).count == 8)
        // Top, east and north become two triangles each. Bottom, west and south stay.
        #expect(change.brush.faces.count == 9)
        for index in [1, 3, 5] { #expect(change.brush.faces.contains(Self.box.faces[index])) }
    }

    @Test("An edge moved along keeps walls flat, so their number stays")
    func moveEdge() throws {
        let change = try #require(try moving(Self.box, [[64, 0, 64], [64, 64, 64]], by: [32, 0, 0]))
        #expect(change.brush.faces.count == 6)
        #expect(places(change.brush).contains([96, 0, 64]) && places(change.brush).contains([96, 64, 64]))
        // Only the east wall leans. The others keep their planes, and so their text.
        for index in [0, 1, 3, 4, 5] { #expect(change.brush.faces[index] == Self.box.faces[index]) }
    }

    @Test("A corner dropped on another becomes one with it")
    func weld() throws {
        let change = try #require(
            try moving(Self.box, [[64, 0, 64], [64, 64, 64]], by: [0, 0, -64]))
        #expect(places(change.brush).count == 6)
        #expect(change.brush.faces.count == 5)
    }

    @Test("A move that would leave a dent, a flat brush or nothing is refused")
    func refusals() throws {
        // Into the brush, past the plane of its neighbours.
        #expect(try moving(Self.box, [[64, 64, 64]], by: [-48, -48, -48]) == nil)
        // The whole top onto the bottom, and through it.
        let top: [MapPoint] = [[0, 0, 64], [64, 0, 64], [0, 64, 64], [64, 64, 64]]
        #expect(try moving(Self.box, top, by: [0, 0, -64]) == nil)
        #expect(try moving(Self.box, top, by: [0, 0, -96]) == nil)
        #expect(try moving(Self.box, top, by: [.nan, 0, 0]) == nil)
    }

    @Test("All corners together move the brush")
    func moveAll() throws {
        let all = MapBox(minimum: .zero, maximum: [64, 64, 64]).corners
        let change = try #require(try moving(Self.box, all, by: [8, 16, 24]))
        #expect(places(change.brush) == Set(all.map { $0 + [8, 16, 24] }))
        #expect(change.brush.faces.count == 6)
    }

    @Test("A wall that only moves keeps the points the file had, with fractions and all")
    func wallsThatMove() throws {
        var brush = Self.box
        // The top's plane, from points that are no corners.
        brush.faces[0].points = MapPlanePoints([10.25, 20.5, 64], [30.75, 20.5, 64], [30.75, 3.125, 64])
        let top: [MapPoint] = [[0, 0, 64], [64, 0, 64], [0, 64, 64], [64, 64, 64]]
        let change = try #require(try moving(brush, top, by: [0, 8, 16]))
        #expect(change.brush.faces[0].points == brush.faces[0].points.map { $0 + [0, 8, 16] })
        // In a game that reads whole points the wall gets whole ones.
        let quake = try #require(try moving(brush, top, by: [0, 8, 16], dialect: GameProfile.quake.map))
        #expect(quake.brush.faces.allSatisfy { $0.points.isWhole })
    }

    @Test("Each new wall gets the texture of the wall it came from")
    func textures() throws {
        var brush = Self.box
        for index in brush.faces.indices { brush.faces[index].texture = "wall\(index)" }
        let change = try #require(try moving(brush, [[64, 64, 64]], by: [16, 16, 16]))
        #expect(change.brush.faces.map(\.texture) == [0, 0, 1, 2, 2, 3, 4, 4, 5].map { "wall\($0)" })
    }

    @Test("A locked texture turns with a wall that leans, and stays where the wall didn't move")
    func lock() throws {
        let places: [MapPoint] = [[64, 0, 64], [64, 64, 64]]
        let change = try #require(try moving(Self.box, places, by: [48, 0, 0], locks: true))
        let old = try #require(BrushShape(Self.box, dialect: .everything).faces.first { $0.index == 2 })
        let new = try #require(BrushShape(change.brush, dialect: .everything).faces.first { $0.index == 2 })
        for corner: MapPoint in [[64, 0, 0], [64, 64, 0]] {
            let shift =
                old.placement.coordinate(at: corner, pictureSize: .one)
                - new.placement.coordinate(at: corner, pictureSize: .one)
            #expect(abs(shift.x) < 0.01 && abs(shift.y) < 0.01)
        }
        // The wall is 80 units long now, and so is the texture on it: it isn't stretched.
        let ends = [MapPoint(64, 0, 0), MapPoint(112, 0, 64)].map {
            new.placement.coordinate(at: $0, pictureSize: .one)
        }
        #expect(abs(abs(ends[0].y - ends[1].y) - 80) < 0.01)
        #expect(change.slidingWalls.isEmpty)
    }

    @Test("In Quake and Quake II every wall has whole points, on a grid or off it")
    func wholePoints() throws {
        for dialect in [GameProfile.quake.map, GameProfile.quake2.map] {
            for offset: MapPoint in [[16, 8, 24], [3.5, 2.25, 9.75]] {
                let change = try #require(try moving(Self.box, [[64, 64, 64]], by: offset, dialect: dialect))
                #expect(BrushShape(change.brush, dialect: dialect).problem == nil)
                for face in change.brush.faces { #expect(face.points.isWhole) }
            }
        }
    }

    /// How a game reads a map that never moves a wall, and how one does that rounds the distances of walls.
    private static let readings = [
        MapDialect(formats: [.standard], comments: .script, snapsPlanes: false), .everything,
    ]

    @Test("Random corners moved by random steps are refused or give exactly those corners", arguments: readings)
    func random(dialect: MapDialect) throws {
        var random = SeededRandom(seed: 5)
        var (made, refused, farthest) = (0, 0, 0.0)
        for _ in 0..<200 {
            var brush = Self.box
            for _ in 0..<8 {
                let corners = try #require(BrushCorners(brush, dialect: dialect))
                #expect(corners.points.allSatisfy { $0.isWhole })
                let moved = Set(
                    (0..<Int.random(in: 1...3, using: &random)).map { _ in
                        Int.random(in: corners.points.indices, using: &random)
                    })
                let step = { Double(Int.random(in: -3...3, using: &random)) * 8 }
                let offset = MapPoint(step(), step(), step())
                let change = brush.movingCorners(
                    moved, of: corners, by: offset, dialect: dialect, locksTextures: true)
                guard let change else {
                    refused += 1
                    continue
                }
                made += 1
                let expected = corners.points.enumerated().map { $1 + (moved.contains($0) ? offset : .zero) }
                let shape = BrushShape(change.brush, dialect: dialect)
                #expect(shape.problem == nil)
                for corner in shape.faces.flatMap(\.corners) {
                    farthest = max(farthest, expected.map { ($0 - corner).length }.min() ?? 1)
                }
                for point in expected {
                    #expect(abs(shape.faces.map { $0.plane.height(of: point) }.max() ?? 1) < 0.02)
                }
                brush = change.brush
            }
        }
        #expect(made > 400 && refused > 100, "\(made) made, \(refused) refused")
        // A game that rounds a wall's distance moves the corner where it meets another at a flat angle.
        #expect(farthest < (dialect.snapsPlanes ? 0.75 : 0.001), "\(farthest)")
    }
}
