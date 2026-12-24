// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

/// The shapes that the Draw tool makes (5.2b, T5.1, T5.7).
@Suite("Brush forms")
struct BrushFormTests {
    /// The box that most forms fill.
    private static let box = MapBox(minimum: [-64, 0, 16], maximum: [64, 96, 144])

    /// The games that read brushes in different ways.
    private static let games: [GameID] = [.quake, .quake2, .quake3, .fakk2]

    /// Makes a form.
    ///
    /// - Parameters:
    ///   - form: The form.
    ///   - sides: Its sides.
    ///   - box: The box to fill.
    ///   - axis: The axis it runs along.
    ///   - dialect: How the game reads it.
    /// - Returns: The shapes of its brushes.
    private func shapes(
        _ form: BrushForm, sides: Int = 8, in box: MapBox = box, along axis: MapAxis? = nil,
        dialect: MapDialect = ShapeSamples.dialect
    ) -> [BrushShape] {
        form.brushes(
            filling: box, along: axis, sides: sides, thickness: 16, like: nil, format: .standard, dialect: dialect
        ).map { BrushShape($0, dialect: dialect) }
    }

    /// Returns how far the box around some brushes is from another box.
    ///
    /// - Parameters:
    ///   - brushes: The brushes.
    ///   - box: The other box.
    ///   - dialect: How the game reads the brushes.
    /// - Returns: The larger of the distances between their lowest and between their highest corners.
    private func miss(_ brushes: [MapDocument.Brush], _ box: MapBox, _ dialect: MapDialect) -> Double {
        var around = MapBox.empty
        for brush in brushes { around.insert(BrushShape(brush, dialect: dialect).box) }
        return max((around.minimum - box.minimum).length, (around.maximum - box.maximum).length)
    }

    @Test("Every form is made of proper brushes that together fill the box", arguments: games)
    func fills(game: GameID) {
        let dialect = GameProfile.profile(for: game).map
        for form in BrushForm.allCases {
            for sides in form.sides == nil ? [0] : [3, 4, 5, 6, 8, 12, 16] {
                for axis in [nil] + MapAxis.allCases.map(Optional.some) {
                    for size: MapPoint in [[128, 96, 128], [16, 200, 64], [64, 64, 8], [1_000, 333, 77]] {
                        let box = MapBox(minimum: [-7, 13, 16], maximum: MapPoint(-7, 13, 16) + size)
                        let made = form.brushes(
                            filling: box, along: axis, sides: sides, thickness: 16, like: nil, format: .standard,
                            dialect: dialect)
                        let shapes = made.map { BrushShape($0, dialect: dialect) }
                        #expect(shapes.allSatisfy { $0.problem == nil && $0.unusedFaces.isEmpty })
                        // The compiler moves a wall by up to 0.01, which a pointed top feels most.
                        #expect(miss(made, box, dialect) < (dialect.hasWholePoints ? 1.0 : 0.05))
                        if !dialect.hasWholePoints { #expect(miss(made, box, dialect.exact) < 0.001) }
                        if dialect.hasWholePoints {
                            #expect(made.allSatisfy { $0.faces.allSatisfy { $0.points.isWhole } })
                        }
                    }
                }
            }
        }
    }

    @Test("A wedge has five walls and rises along the longer side, or across the view it is drawn in")
    func wedge() throws {
        let ramp = try #require(shapes(.wedge).first)
        #expect(ramp.faces.count == 5)
        // The box is longer along x.
        #expect(ramp.faces.contains { $0.plane.normal.x < -0.5 && $0.plane.normal.z > 0.5 })
        let side = try #require(shapes(.wedge, along: .x).first)
        #expect(side.faces.contains { $0.plane.normal.y < -0.5 && $0.plane.normal.z > 0.5 })
    }

    @Test("A cylinder stands up, or lies along the axis of the view, with flat sides to the box")
    func cylinder() throws {
        let post = try #require(shapes(.cylinder).first)
        #expect(post.faces.count == 10)
        for normal: SIMD3<Double> in [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]] {
            #expect(post.faces.contains { $0.plane.normal == normal })
        }
        let log = try #require(shapes(.cylinder, along: .y).first)
        #expect(log.faces.filter { $0.corners.count == 8 }.map(\.plane.normal.y).sorted() == [-1, 1])
        #expect(try #require(shapes(.cylinder, sides: 4).first).faces.count == 6)
    }

    @Test("A cone and a sphere have a point at the top")
    func points() throws {
        for form in [BrushForm.cone, .sphere] {
            let shape = try #require(shapes(form).first)
            #expect(shape.faces.count == (form == .cone ? 9 : 32))
            let top = Set(shape.faces.flatMap(\.corners).filter { $0.z > 143.99 }.map { $0.tidied(parts: 1000) })
            #expect(top == [[0, 48, 144]])
        }
    }

    @Test("An arch is a ring of blocks that share their corners, open at the bottom")
    func arch() {
        let blocks = shapes(.arch)
        #expect(blocks.count == 8)
        // It spans the longer side, x, and goes through the box along y.
        #expect(blocks.allSatisfy { $0.box.minimum.y == 0 && $0.box.maximum.y == 96 })
        let corners = blocks.map { Set($0.faces.flatMap(\.corners).map { $0.tidied(parts: 100) }) }
        for (block, next) in zip(corners, corners.dropFirst()) { #expect(block.intersection(next).count == 4) }
        let doorway = MapPoint(0, 48, 40)
        #expect(blocks.allSatisfy { shape in shape.faces.contains { $0.plane.height(of: doorway) > 1 } })
        // Blocks don't overlap: no block holds the middle of another.
        for (index, block) in blocks.enumerated() {
            for other in blocks.indices where other != index {
                #expect(blocks[other].faces.contains { $0.plane.height(of: block.box.center) > 0 })
            }
        }
    }

    @Test("The largest forms are quick enough to be made at every step of a drag")
    func speed() {
        for form in BrushForm.allCases {
            let time = ContinuousClock().measure {
                for _ in 0..<10 { #expect(!shapes(form, sides: 32).isEmpty) }
            }
            print("A \(form) takes \(time / 10)")
            #expect(time / 10 < .milliseconds(100))
        }
    }

    @Test("Everything gets the texture and scale of the face it follows")
    func textures() {
        var face = ShapeSamples.box(.zero, [8, 8, 8]).faces[0]
        face.projection = .standard(MapTextureProjection(shift: [5, 5], rotation: 45, scale: [0.25, 0.25]))
        let made = BrushForm.cylinder.brushes(
            filling: Self.box, along: nil, sides: 6, thickness: 16, like: face, format: .standard,
            dialect: ShapeSamples.dialect)
        for wall in made.flatMap(\.faces) {
            #expect(wall.texture == "sample")
            guard case .standard(let projection) = wall.projection else {
                Issue.record("another format")
                continue
            }
            #expect(projection.scale == [0.25, 0.25] && projection.rotation == 0)
        }
    }
}
