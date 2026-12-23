// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

/// Textures that stay on their walls (4.1b, T4.4).
@Suite("Texture lock")
struct TextureLockTests {
    /// The three ways a map says how a texture lies.
    private static let projections: [MapFaceProjection] = [
        .standard(MapTextureProjection(shift: [13, -40], rotation: 0, scale: [0.5, 0.25])),
        .standard(MapTextureProjection(shift: [13, -40], rotation: 30, scale: [1, -2])),
        .valve(
            MapValveProjection(
                horizontal: [0.8, 0.6, 0], vertical: [0, 0.6, -0.8], shift: [3.5, 7], rotation: 0, scale: [0.5, 2])),
        .primitive(MapTextureMatrix(s: [0.01, 0.002, 0.3], t: [-0.001, 0.02, 0.7])),
    ]

    /// Makes a brush with a sloping top.
    ///
    /// - Parameter projection: How its textures lie.
    /// - Returns: The brush.
    private static func wedge(_ projection: MapFaceProjection) -> MapDocument.Brush {
        var faces = ShapeSamples.faces(of: MapBox(minimum: [32, 16, 0], maximum: [160, 112, 64]))
        faces[0] = ShapeSamples.face([32, 112, 64], [160, 112, 40], [160, 16, 40])
        for index in faces.indices { faces[index].projection = projection }
        return MapDocument.Brush(faces: faces)
    }

    /// Changes a brush and returns the farthest that any corner's place on the picture went, in texels of a picture
    /// 64 wide and high.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - change: The change.
    ///   - dialect: How the game reads the map.
    /// - Returns: The distance across or down, the larger.
    /// - Throws: An error when the change breaks the brush.
    private func slide(
        of brush: MapDocument.Brush, by change: MapTransform, dialect: MapDialect
    ) throws -> Double {
        let changed = try #require(brush.transformed(by: change, dialect: dialect, locksTextures: true))
        let before = BrushShape(brush, dialect: dialect)
        let after = BrushShape(changed, dialect: dialect)
        try #require(before.faces.count == after.faces.count)
        return zip(before.faces, after.faces).flatMap { old, new in
            old.corners.map { corner in
                let first = old.placement.coordinate(at: corner, pictureSize: [64, 64])
                let second = new.placement.coordinate(at: change(corner), pictureSize: [64, 64])
                return max(abs(first.x - second.x), abs(first.y - second.y)) * 64
            }
        }.max() ?? .infinity
    }

    @Test("Moves, quarter turns and flips keep every texture in place in each format", arguments: projections)
    func exact(projection: MapFaceProjection) throws {
        let brush = Self.wedge(projection)
        var changes = [MapTransform.move(by: [24, -40, 8]), .flip(.x, about: [96, 0, 0]), .flip(.z, about: .zero)]
        changes += [90, 180, 270].map { .turn(.z, degrees: $0, about: [96, 64, 32]) }
        for change in changes {
            #expect(try slide(of: brush, by: change, dialect: ShapeSamples.dialect) < 0.01)
        }
    }

    @Test("Where the game drops fractions, the texture is off by half a texel at most")
    func wholeShifts() throws {
        for dialect in [GameProfile.fakk2.map, GameProfile.quake.map] {
            let brush = Self.wedge(.standard(MapTextureProjection(shift: [13, -40], rotation: 0, scale: [0.5, 0.3])))
            for change in [MapTransform.move(by: [25, -41, 7]), .turn(.z, degrees: 90, about: [97, 64, 32])] {
                #expect(try slide(of: brush, by: change, dialect: dialect) <= 0.51)
            }
        }
    }

    @Test("Valve's format and brush primitives keep the texture through any change")
    func anyChange() throws {
        let changes: [MapTransform] = [
            .turn(.x, degrees: 33, about: [9, 9, 9]), .turn(.y, degrees: -71, about: .zero),
            .scale(by: [2, 0.5, 1.5], about: [32, 16, 0]), .shear(.x, along: .z, by: 0.5, about: .zero),
        ]
        for projection in Self.projections.suffix(2) {
            for change in changes {
                #expect(try slide(of: Self.wedge(projection), by: change, dialect: ShapeSamples.dialect) < 0.01)
            }
        }
    }

    @Test("Scaling a box stretches the oldest format's textures with it")
    func scaling() throws {
        var brush = ShapeSamples.box([0, 0, 0], [64, 64, 64])
        for index in brush.faces.indices {
            brush.faces[index].projection = .standard(
                MapTextureProjection(shift: [5, 6], rotation: 0, scale: [0.5, 0.5]))
        }
        #expect(try slide(of: brush, by: .scale(by: [2, 3, 0.5], about: .zero), dialect: ShapeSamples.dialect) < 0.01)
    }

    @Test("Without the lock a move leaves the numbers alone, and a turn of Valve's axes keeps them on the wall")
    func unlocked() throws {
        for projection in Self.projections {
            let brush = Self.wedge(projection)
            let moved = try #require(
                brush.transformed(by: .move(by: [24, 8, 8]), dialect: ShapeSamples.dialect, locksTextures: false))
            #expect(moved.faces.allSatisfy { $0.projection == projection })
        }
        let valve = MapFaceProjection.valve(
            MapValveProjection(horizontal: [1, 0, 0], vertical: [0, 0, -1], shift: [3, 4], rotation: 0, scale: .one))
        let turned = try #require(
            Self.wedge(valve).transformed(
                by: .turn(.z, degrees: 90, about: .zero), dialect: ShapeSamples.dialect, locksTextures: false))
        guard case .valve(let result) = turned.faces[5].projection else {
            Issue.record("Another format")
            return
        }
        #expect(result.horizontal == [0, 1, 0] && result.shift == [3, 4])
    }

    @Test("A move that leaves a texture where it was doesn't touch its numbers")
    func untouchedNumbers() throws {
        let odd = MapFaceProjection.standard(MapTextureProjection(shift: [3.7, 4.2], rotation: 0, scale: [0.5, 0.5]))
        let brush = ShapeSamples.box([0, 0, 0], [64, 64, 64])
        var faces = brush.faces
        faces[0].projection = odd
        let moved = try #require(
            MapDocument.Brush(faces: faces).transformed(
                by: .move(by: [0, 0, 8]), dialect: GameProfile.quake3.map, locksTextures: true))
        #expect(moved.faces[0].projection == odd)
    }
}
