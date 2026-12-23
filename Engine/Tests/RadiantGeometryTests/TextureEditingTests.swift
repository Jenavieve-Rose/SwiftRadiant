// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

/// The numbers of a texture on a wall, and fitting and aligning it (4.2a, 4.2c).
@Suite("Texture editing")
struct TextureEditingTests {
    /// The size of the picture on the walls.
    private static let picture = SIMD2(128.0, 64.0)

    /// The three formats.
    private static let formats = MapFormat.allCases

    /// Makes the wall of a brush, 128 units wide and 96 high, that faces east or leans.
    ///
    /// - Parameters:
    ///   - format: The format its texture lies in.
    ///   - leans: Whether it leans back.
    ///   - dialect: How the game reads the map.
    /// - Returns: The wall's shape and its unturned placement.
    /// - Throws: An error when there is no such wall.
    private func wall(
        _ format: MapFormat, leans: Bool = false, dialect: MapDialect = ShapeSamples.dialect
    ) throws -> (shape: BrushShape.Face, projection: MapFaceProjection) {
        var faces = ShapeSamples.faces(of: MapBox(minimum: [0, 16, 8], maximum: [64, 144, 104]))
        if leans { faces[2] = ShapeSamples.face([40, 16, 104], [40, 144, 104], [64, 144, 8]) }
        let shape = BrushShape(MapDocument.Brush(faces: faces), dialect: dialect)
        let face = try #require(shape.faces.first { $0.index == 2 })
        return (face, .unturned(in: format, facing: face.plane, scale: .one, pictureSize: Self.picture))
    }

    /// Returns the part of the picture that shows on a wall.
    ///
    /// - Parameters:
    ///   - projection: How the texture lies.
    ///   - face: The wall.
    ///   - dialect: How the game reads the map.
    /// - Returns: The smallest and the largest place on the picture, across and down.
    private func shown(
        _ projection: MapFaceProjection, on face: BrushShape.Face, dialect: MapDialect = ShapeSamples.dialect
    ) -> (low: SIMD2<Double>, high: SIMD2<Double>) {
        let placement = TexturePlacement(projection, on: face.plane, dialect: dialect)
        let places = face.corners.map { placement.coordinate(at: $0, pictureSize: Self.picture) }
        return (places.dropFirst().reduce(places[0], pointwiseMin), places.dropFirst().reduce(places[0], pointwiseMax))
    }

    /// Returns `true` if two places are the same but for rounding; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - first: A place.
    ///   - second: Another place.
    /// - Returns: `true` if they are.
    private func isClose(_ first: SIMD2<Double>, _ second: SIMD2<Double>) -> Bool {
        abs(first.x - second.x) < 1e-6 && abs(first.y - second.y) < 1e-6
    }

    @Test("Each number can be set by itself and read back", arguments: formats)
    func numbers(format: MapFormat) throws {
        var (_, projection) = try wall(format)
        let wanted: [(TextureNumber, Double)] = [
            (.scaleX, 0.5), (.scaleY, -2), (.angle, 30), (.shiftX, 12), (.shiftY, -7),
        ]
        for (number, value) in wanted {
            projection = try #require(
                projection.setting(number, to: value, pictureSize: Self.picture, dialect: ShapeSamples.dialect))
        }
        for (number, value) in wanted {
            #expect(abs(projection.value(of: number, pictureSize: Self.picture) - value) < 1e-6, "\(number)")
        }
    }

    @Test("The same numbers look the same in every format")
    func sameLook() throws {
        let looks = try Self.formats.map { format in
            var (face, projection) = try wall(format)
            for (number, value) in [(TextureNumber.angle, 30.0), (.scaleX, 0.5), (.scaleY, 2), (.shiftX, 5)] {
                projection = try #require(
                    projection.setting(number, to: value, pictureSize: Self.picture, dialect: ShapeSamples.dialect))
            }
            return shown(projection, on: face)
        }
        for look in looks { #expect(isClose(look.low, looks[0].low) && isClose(look.high, looks[0].high)) }
    }

    @Test("A scale of 0 is refused, and a game that drops fractions gets whole shifts")
    func limits() throws {
        let (_, projection) = try wall(.standard)
        let quake = GameProfile.quake.map
        #expect(projection.setting(.scaleX, to: 0, pictureSize: Self.picture, dialect: quake) == nil)
        let shifted = projection.setting(.shiftX, to: 3.6, pictureSize: Self.picture, dialect: quake)
        #expect(shifted?.value(of: .shiftX, pictureSize: Self.picture) == 4)
    }

    @Test("Fit shows the whole picture once, at any angle and on a wall that leans", arguments: formats)
    func fitting(format: MapFormat) throws {
        for leans in [false, true] {
            let (face, plain) = try wall(format, leans: leans)
            for angle in [0.0, 30, 135, 200, 270] {
                let turned = try #require(
                    plain.setting(.angle, to: angle, pictureSize: Self.picture, dialect: ShapeSamples.dialect))
                let fitted = turned.fitted(
                    to: face, times: .one, pictureSize: Self.picture, dialect: ShapeSamples.dialect)
                let (low, high) = shown(fitted, on: face)
                #expect(isClose(high - low, .one), "\(angle)")
                #expect(isClose(low, low.rounded(.toNearestOrAwayFromZero)), "\(angle)")
            }
        }
    }

    @Test("Fit can show the picture several times")
    func fittingTimes() throws {
        let (face, plain) = try wall(.standard)
        let fitted = plain.fitted(to: face, times: [3, 2], pictureSize: Self.picture, dialect: ShapeSamples.dialect)
        let (low, high) = shown(fitted, on: face)
        #expect(isClose(high - low, [3, 2]))
    }

    @Test("Where the game drops fractions, a fitted picture is off by half a texel at most")
    func fittingWhole() throws {
        let dialect = GameProfile.fakk2.map
        let (face, plain) = try wall(.standard, leans: true, dialect: dialect)
        let fitted = plain.fitted(to: face, times: .one, pictureSize: Self.picture, dialect: dialect)
        let low = shown(fitted, on: face, dialect: dialect).low * Self.picture
        let gap = low - (low / Self.picture).rounded(.toNearestOrAwayFromZero) * Self.picture
        #expect(max(abs(gap.x), abs(gap.y)) <= 0.5 + 1e-9)
        for number in [TextureNumber.shiftX, .shiftY] {
            let shift = fitted.value(of: number, pictureSize: Self.picture)
            #expect(shift == shift.rounded())
        }
    }

    @Test("Align moves the picture's edge to the wall's and changes neither scale nor angle", arguments: formats)
    func aligning(format: MapFormat) throws {
        var (face, projection) = try wall(format)
        projection = try #require(
            projection.setting(.shiftX, to: 37, pictureSize: Self.picture, dialect: ShapeSamples.dialect))
        projection = try #require(
            projection.setting(.shiftY, to: 11, pictureSize: Self.picture, dialect: ShapeSamples.dialect))
        let isWhole = { (place: Double) in abs(place - place.rounded()) < 1e-6 }
        for edge in TextureEdge.allCases {
            let aligned = projection.aligned(
                edge, on: face, pictureSize: Self.picture, dialect: ShapeSamples.dialect)
            let (low, high) = shown(aligned, on: face)
            switch edge {
            case .left: #expect(isWhole(low.x))
            case .right: #expect(isWhole(high.x))
            case .top: #expect(isWhole(low.y))
            case .bottom: #expect(isWhole(high.y))
            case .center: #expect(isWhole((low.x + high.x) / 2 - 0.5) && isWhole((low.y + high.y) / 2 - 0.5))
            }
            #expect(aligned.value(of: .scaleX, pictureSize: Self.picture) == 1)
            #expect(abs(aligned.value(of: .angle, pictureSize: Self.picture)) < 1e-9)
        }
    }

    @Test("A brush primitive keeps the size of its texels when it gets a picture of another size")
    func otherPicture() throws {
        let (_, projection) = try wall(.brushPrimitives)
        let changed = projection.changingPicture(from: Self.picture, to: [32, 256])
        #expect(changed.value(of: .scaleX, pictureSize: [32, 256]) == 1)
        #expect(changed.value(of: .scaleY, pictureSize: [32, 256]) == 1)
    }

    @Test("A placement copied to a wall that faces another way keeps its numbers", arguments: formats)
    func copying(format: MapFormat) throws {
        var (_, projection) = try wall(format)
        for (number, value) in [(TextureNumber.angle, 30.0), (.scaleX, 0.5), (.shiftX, 5)] {
            projection = try #require(
                projection.setting(number, to: value, pictureSize: Self.picture, dialect: ShapeSamples.dialect))
        }
        let box = ShapeSamples.shape(ShapeSamples.faces(of: MapBox(minimum: .zero, maximum: .one * 64)))
        let floor = try #require(box.faces.first)
        let copied = projection.copied(to: floor.plane, pictureSize: Self.picture)
        for (number, value) in [(TextureNumber.angle, 30.0), (.scaleX, 0.5), (.scaleY, 1), (.shiftX, 5)] {
            #expect(abs(copied.value(of: number, pictureSize: Self.picture) - value) < 1e-9)
        }
        // The picture lies in the wall, and isn't stretched along it.
        let placement = TexturePlacement(copied, on: floor.plane, dialect: ShapeSamples.dialect)
        let down = SIMD3(placement.vertical.x, placement.vertical.y, placement.vertical.z)
        #expect(abs(down.dot(floor.plane.normal)) < 1e-9)
    }
}
