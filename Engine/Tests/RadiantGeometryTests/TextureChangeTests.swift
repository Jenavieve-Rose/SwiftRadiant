// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

/// Moving, scaling and turning a wall or a curve on its picture (5.4, T5.9).
@Suite("Changes on the picture")
struct TextureChangeTests {
    /// The size of the picture.
    private static let picture = SIMD2(128.0, 64.0)

    /// The changes that are tried, in parts of the picture.
    private static let changes: [TextureChange] = [
        .shift([0.25, -1.5]), .scale([2, 0.5], about: [0.5, 0.25]), .scale([-1, 1], about: [1, 1]),
        .turn(30, about: [0.5, 0.5]), .turn(-90, about: [0, 2]), .turn(180, about: .zero),
    ]

    /// Makes the walls of a brush that has straight, leaning and slanted sides.
    ///
    /// - Parameter dialect: How the game reads the map.
    /// - Returns: The walls.
    private func walls(_ dialect: MapDialect) -> [BrushShape.Face] {
        var faces = ShapeSamples.faces(of: MapBox(minimum: [0, 16, 8], maximum: [64, 144, 104]))
        faces[2] = ShapeSamples.face([40, 16, 104], [40, 144, 104], [64, 144, 8])
        faces.append(ShapeSamples.face([0, 48, 104], [32, 16, 104], [32, 16, 60]))
        return BrushShape(MapDocument.Brush(faces: faces), dialect: dialect).faces
    }

    /// Returns a placement that is shifted, scaled, turned and mirrored.
    ///
    /// - Parameters:
    ///   - format: The map's format.
    ///   - wall: The wall.
    ///   - dialect: How the game reads the map.
    /// - Returns: The placement.
    /// - Throws: An error when a number is refused.
    private func placement(
        _ format: MapFormat, on wall: BrushShape.Face, _ dialect: MapDialect
    ) throws -> MapFaceProjection {
        var projection = MapFaceProjection.unturned(
            in: format, facing: wall.plane, scale: .one, pictureSize: Self.picture)
        for (number, value) in [(TextureNumber.angle, 45.0), (.scaleX, 0.5), (.scaleY, -2), (.shiftX, 12)] {
            projection = try #require(
                projection.setting(number, to: value, pictureSize: Self.picture, dialect: dialect))
        }
        return projection
    }

    @Test("Each corner of a wall goes where the change says, in every format", arguments: MapFormat.allCases)
    func everyFormat(format: MapFormat) throws {
        let dialect = ShapeSamples.dialect
        for wall in walls(dialect) {
            let old = try placement(format, on: wall, dialect)
            let unit = old.unit(pictureSize: Self.picture)
            let before = TexturePlacement(old, on: wall.plane, dialect: dialect)
            for change in Self.changes {
                let new = old.changed(by: change, on: wall, pictureSize: Self.picture, dialect: dialect)
                let after = TexturePlacement(new, on: wall.plane, dialect: dialect)
                for corner in wall.corners {
                    let wanted = change.place(
                        of: before.coordinate(at: corner, pictureSize: Self.picture), unit: unit)
                    let gap = after.coordinate(at: corner, pictureSize: Self.picture) - wanted
                    #expect(max(abs(gap.x), abs(gap.y)) < 1e-6, "\(change)")
                }
            }
        }
    }

    @Test("A game that reads whole numbers is at most a pixel off")
    func wholeNumbers() throws {
        let dialect = GameProfile.quake.map
        for wall in walls(dialect) {
            let old = try placement(.standard, on: wall, dialect)
            let before = TexturePlacement(old, on: wall.plane, dialect: dialect)
            let change = TextureChange.shift([0.3, 0.7])
            let new = old.changed(by: change, on: wall, pictureSize: Self.picture, dialect: dialect)
            #expect(new.value(of: .shiftX, pictureSize: Self.picture).truncatingRemainder(dividingBy: 1) == 0)
            let after = TexturePlacement(new, on: wall.plane, dialect: dialect)
            for corner in wall.corners {
                let wanted = before.coordinate(at: corner, pictureSize: Self.picture) + [0.3, 0.7]
                let gap = (after.coordinate(at: corner, pictureSize: Self.picture) - wanted) * Self.picture
                #expect(max(abs(gap.x), abs(gap.y)) <= 1)
            }
        }
    }

    @Test("Every point of a curve goes where the change says, and its shape stays")
    func curves() {
        let box = MapBox(minimum: .zero, maximum: [64, 64, 128])
        let patch = PatchForm.cylinder.patch(filling: box, along: nil, points: [3, 3], like: nil)
            .laidNaturally(pictureSize: Self.picture, scale: 0.5)
        for change in Self.changes {
            let new = patch.changed(by: change, pictureSize: Self.picture)
            for (old, new) in zip(patch.columns.joined(), new.columns.joined()) {
                let gap = new.textureCoordinate - change.place(of: old.textureCoordinate, unit: Self.picture)
                #expect(max(abs(gap.x), abs(gap.y)) < 1e-6 && new.position == old.position)
            }
        }
    }

    @Test("A turn keeps the picture's sides at right angles, on a picture that isn't square too")
    func turnIsRigid() {
        let turn = TextureChange.turn(90, about: [0.5, 0.5])
        // 64 pixels to the right of the middle become 64 pixels below it, which is a whole picture of 64 rows.
        let place = turn.place(of: [1, 0.5], unit: Self.picture)
        #expect(max(abs(place.x - 0.5), abs(place.y - 1.5)) < 1e-12)
    }

    @Test("Changes are undone by their opposite, without noise in the numbers", arguments: MapFormat.allCases)
    func thereAndBack(format: MapFormat) throws {
        let dialect = ShapeSamples.dialect
        let wall = walls(dialect)[0]
        let old = MapFaceProjection.unturned(in: format, facing: wall.plane, scale: .one, pictureSize: Self.picture)
        let turned = old.changed(
            by: .turn(90, about: [0.5, 0.5]), on: wall, pictureSize: Self.picture, dialect: dialect)
        let back = turned.changed(
            by: .turn(-90, about: [0.5, 0.5]), on: wall, pictureSize: Self.picture, dialect: dialect)
        for number in TextureNumber.allCases {
            let gap =
                back.value(of: number, pictureSize: Self.picture) - old.value(of: number, pictureSize: Self.picture)
            #expect(abs(gap) < 1e-9, "\(number)")
        }
    }
}
