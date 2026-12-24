// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

extension MapDocument.Brush {
    /// Cuts one other brush out of this one.
    ///
    /// - Parameters:
    ///   - cutter: The other brush.
    ///   - dialect: How the game reads the numbers.
    /// - Returns: What is left, or `nil` when the two don't share any space.
    fileprivate func subtracting(_ cutter: MapDocument.Brush, dialect: MapDialect) -> [MapDocument.Brush]? {
        BrushCutter(cutter, dialect: dialect).flatMap { subtracting([$0], dialect: dialect) }
    }
}

/// Hollow, Merge, Subtract and Intersect (5.2a, T5.1, T5.6, T5.7).
@Suite("Combining brushes")
struct BrushCombiningTests {
    /// How the brushes of most tests are read.
    private static let dialect = ShapeSamples.dialect

    /// The games that read brushes in different ways.
    private static let games: [GameID] = [.quake, .quake2, .quake3, .fakk2]

    /// Makes a box with one texture.
    ///
    /// - Parameters:
    ///   - minimum: The corner with the smallest coordinates.
    ///   - maximum: The corner with the largest coordinates.
    ///   - texture: The texture.
    /// - Returns: The brush.
    private func box(_ minimum: MapPoint, _ maximum: MapPoint, _ texture: String = "wall") -> MapDocument.Brush {
        var brush = ShapeSamples.box(minimum, maximum)
        for index in brush.faces.indices { brush.faces[index].texture = texture }
        return brush
    }

    /// Returns the boxes around some brushes, the lowest first.
    ///
    /// - Parameter brushes: The brushes.
    /// - Returns: The boxes.
    private func boxes(_ brushes: [MapDocument.Brush]) -> [MapBox] {
        brushes.map { BrushShape($0, dialect: Self.dialect).box }
            .sorted { ($0.minimum.x, $0.minimum.y, $0.minimum.z) < ($1.minimum.x, $1.minimum.y, $1.minimum.z) }
    }

    // MARK: Subtract

    @Test("A door cut from a wall leaves the two sides and the part above")
    func door() throws {
        let wall = box(.zero, [256, 16, 128])
        let pieces = try #require(wall.subtracting(box([96, -8, 0], [160, 24, 96], "cutter"), dialect: Self.dialect))
        #expect(pieces.count == 3)
        for piece in pieces {
            let shape = BrushShape(piece, dialect: Self.dialect)
            #expect(shape.problem == nil && shape.unusedFaces.isEmpty)
            // The new walls get the wall's texture, as in id's editor.
            #expect(piece.faces.allSatisfy { $0.texture == "wall" })
        }
        let volume = boxes(pieces).map { $0.size.x * $0.size.y * $0.size.z }.reduce(0, +)
        #expect(volume == 256 * 16 * 128 - 64 * 16 * 96)
    }

    @Test("A cutter that covers a brush leaves nothing, and one that only touches it changes nothing")
    func covering() {
        let brush = box([0, 0, 0], [64, 64, 64])
        #expect(brush.subtracting(box([-8, -8, -8], [72, 72, 72]), dialect: Self.dialect)?.isEmpty == true)
        #expect(brush.subtracting(brush, dialect: Self.dialect)?.isEmpty == true)
        #expect(brush.subtracting(box([64, 0, 0], [128, 64, 64]), dialect: Self.dialect) == nil)
        #expect(brush.subtracting(box([200, 0, 0], [264, 64, 64]), dialect: Self.dialect) == nil)
        // The boxes around them overlap, and they don't.
        let turned = box([68, 68, 0], [132, 132, 64])
            .transformed(by: .turn(.z, degrees: 45, about: [100, 100, 0]), dialect: Self.dialect, locksTextures: false)
        #expect(turned.map { brush.subtracting($0, dialect: Self.dialect) == nil } == true)
    }

    @Test("Pieces are joined again only where their textures agree")
    func rejoining() throws {
        // A notch in a corner: three pieces by id's cuts, two of which make one box.
        let brush = box(.zero, [64, 64, 64])
        let notch = box([32, 32, -8], [72, 72, 72])
        #expect(try #require(brush.subtracting(notch, dialect: Self.dialect)).count == 2)
        let halves = [box(.zero, [32, 64, 64]), box([32, 0, 0], [64, 64, 64], "other")]
        #expect(MapDocument.Brush.rejoined(halves, dialect: Self.dialect).count == 2)
        #expect(
            MapDocument.Brush.rejoined([halves[0], box([32, 0, 0], [64, 64, 64])], dialect: Self.dialect).count == 1)
    }

    @Test("A round cutter leaves a wall in few pieces, and quickly")
    func roundCutter() throws {
        let wall = box([-200, -200, -200], [200, 200, 200])
        for (form, limit) in [(BrushForm.cylinder, 34), (.sphere, 130)] {
            let cutters = form.brushes(
                filling: MapBox(minimum: [-96, -96, -96], maximum: [96, 96, 96]), along: nil, sides: 16, thickness: 0,
                like: nil, format: .standard, dialect: Self.dialect
            ).compactMap { BrushCutter($0, dialect: Self.dialect) }
            var pieces: [MapDocument.Brush] = []
            let time = try ContinuousClock().measure {
                pieces = try #require(wall.subtracting(cutters, dialect: Self.dialect))
            }
            print("A \(form) leaves \(pieces.count) pieces in \(time)")
            #expect(pieces.count <= limit)
            // A quarter of a second for the ball when nothing else runs. Under Thread Sanitizer it takes many times that.
            #expect(time < .seconds(5) || !SpeedTests.areMeaningful)
        }
    }

    // MARK: Hollow

    @Test("A hollow box is six walls that meet without overlapping")
    func hollow() throws {
        var brush = box(.zero, [128, 128, 128])
        for index in brush.faces.indices {
            brush.faces[index].texture = "wall\(index)"
            brush.faces[index].projection = .standard(
                MapTextureProjection(shift: [Double(index), 3], rotation: 0, scale: [0.5, 0.5]))
        }
        let walls = try brush.hollowed(thickness: 16, dialect: Self.dialect)
        #expect(walls.count == 6)
        let volume = boxes(walls).map { $0.size.x * $0.size.y * $0.size.z }.reduce(0, +)
        #expect(volume == 128 * 128 * 128 - 96 * 96 * 96)
        // Each wall shows inside what it shows outside, at the same place.
        for (index, wall) in walls.enumerated() {
            #expect(wall.faces.last?.texture == "wall\(index)")
            #expect(wall.faces.last?.projection == brush.faces[index].projection)
        }
    }

    @Test("Walls as thick as half the brush, or without any thickness, are refused")
    func tooThick() throws {
        let brush = box(.zero, [128, 64, 128])
        #expect(try brush.hollowed(thickness: 31, dialect: Self.dialect).count == 6)
        for thickness in [32, 40, 1_000, .infinity] {
            #expect(throws: CombiningProblem.wallsTooThick) {
                try brush.hollowed(thickness: thickness, dialect: Self.dialect)
            }
        }
        for thickness in [0, -8, .nan] {
            #expect(throws: CombiningProblem.wallsTooThin) {
                try brush.hollowed(thickness: thickness, dialect: Self.dialect)
            }
        }
        let open = MapDocument.Brush(faces: Array(brush.faces.prefix(4)))
        #expect(throws: CombiningProblem.brokenBrush) { try open.hollowed(thickness: 8, dialect: Self.dialect) }
    }

    // MARK: Merge

    @Test("Brushes that make one proper shape become one, overlapping or not")
    func merge() throws {
        let three = [box(.zero, [64, 64, 64]), box([64, 0, 0], [96, 64, 64]), box([80, 0, 0], [160, 64, 64])]
        let merged = try MapDocument.Brush.merged(three, dialect: Self.dialect)
        #expect(boxes([merged]) == [MapBox(minimum: .zero, maximum: [160, 64, 64])])
        #expect(merged.faces.count == 6)
    }

    @Test("Of walls on one plane the largest gives its texture")
    func mergeTextures() throws {
        let small = box(.zero, [32, 64, 64], "small")
        let large = box([32, 0, 0], [128, 64, 64], "large")
        let merged = try MapDocument.Brush.merged([small, large], dialect: Self.dialect)
        #expect(merged.faces.filter { $0.texture == "large" }.count == 5)
        #expect(merged.faces.filter { $0.texture == "small" }.count == 1)
    }

    @Test("A corner, a gap or a small notch is refused")
    func mergeRefusals() {
        let brush = box(.zero, [64, 64, 64])
        let others = [
            [box([64, 0, 0], [128, 64, 32])], [box([65, 0, 0], [128, 64, 64])], [box([128, 0, 0], [192, 64, 64])],
            [box([64, 0, 0], [128, 64, 63]), box([64, 1, 63], [128, 64, 64])],
        ]
        for other in others {
            #expect(throws: CombiningProblem.notOneShape) {
                try MapDocument.Brush.merged([brush] + other, dialect: Self.dialect)
            }
        }
    }

    // MARK: Intersect

    @Test("Intersect keeps what all brushes share, with the texture of the wall it came from")
    func intersect() throws {
        let brushes = [
            box(.zero, [64, 64, 64], "one"), box([32, -8, -8], [128, 72, 72], "two"),
            box([-8, -8, 16], [72, 72, 80], "three"),
        ]
        let shared = try MapDocument.Brush.shared(by: brushes, dialect: Self.dialect)
        #expect(boxes([shared]) == [MapBox(minimum: [32, 0, 16], maximum: [64, 64, 64])])
        #expect(shared.faces.map(\.texture).sorted() == ["one", "one", "one", "one", "three", "two"])
        #expect(throws: CombiningProblem.nothingShared) {
            try MapDocument.Brush.shared(by: [brushes[0], box([64, 0, 0], [80, 64, 64])], dialect: Self.dialect)
        }
    }

    // MARK: Random brushes

    /// Makes a brush of a random shape.
    ///
    /// - Parameters:
    ///   - random: The numbers.
    ///   - dialect: How the game reads it.
    /// - Returns: The brush: a box that was turned and had corners cut off.
    private func brush(_ random: inout SeededRandom, _ dialect: MapDialect) -> MapDocument.Brush {
        let number = { (random: inout SeededRandom, range: ClosedRange<Int>) in
            Double(Int.random(in: range, using: &random))
        }
        while true {
            let low = MapPoint(number(&random, -64...0), number(&random, -64...0), number(&random, -64...0))
            let size = MapPoint(number(&random, 24...128), number(&random, 24...128), number(&random, 24...128))
            var brush = box(low, low + size)
            if Bool.random(using: &random) {
                let axis = MapAxis.allCases.randomElement(using: &random) ?? .z
                let turn = MapTransform.turn(axis, degrees: number(&random, 1...89), about: low + size / 2)
                brush = brush.transformed(by: turn, dialect: dialect, locksTextures: true) ?? brush
            }
            for _ in 0..<Int.random(in: 0...2, using: &random) {
                let points = (0..<3).map { _ in
                    MapPoint(number(&random, -96...96), number(&random, -96...96), number(&random, -96...96))
                }
                let parts = brush.cut(by: MapPlanePoints(points[0], points[1], points[2]), dialect: dialect)
                brush = parts?.back ?? parts?.front ?? brush
            }
            let shape = BrushShape(brush, dialect: dialect)
            if shape.problem == nil, all(shape.box.size .> 8) { return brush }
        }
    }

    /// Returns how far a point is inside a brush, or outside if it is negative.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - shape: The brush's shape.
    /// - Returns: The distance to the nearest wall's plane.
    private func depth(_ point: MapPoint, _ shape: BrushShape) -> Double {
        -(shape.faces.map { $0.plane.height(of: point) }.max() ?? .infinity)
    }

    @Test("Of 1,000 random pairs, each result holds exactly the points it should, once", arguments: games)
    func randomPairs(game: GameID) throws {
        let dialect = GameProfile.profile(for: game).map
        var random = SeededRandom(seed: 56)
        // Walls between whole numbers move by up to a unit or so where a game reads only whole ones.
        let margin = dialect.hasWholePoints ? 2.0 : 0.05
        var (subtracted, shared, hollowed, merged) = (0, 0, 0, 0)
        for pair in 0..<250 {
            let (first, second) = (brush(&random, dialect), brush(&random, dialect))
            let shapes = [first, second].map { BrushShape($0, dialect: dialect) }
            let shape = { (brush: MapDocument.Brush) in BrushShape(brush, dialect: dialect) }
            let left = first.subtracting(second, dialect: dialect)
            let common = try? MapDocument.Brush.shared(by: [first, second], dialect: dialect)
            let walls = try? first.hollowed(thickness: 4, dialect: dialect)
            subtracted += left == nil ? 0 : 1
            shared += common == nil ? 0 : 1
            hollowed += walls == nil ? 0 : 1
            // What was cut apart is one brush when the cut-out part is put back.
            let pieces = left ?? [first]
            let whole = try? MapDocument.Brush.merged(pieces + [common].compactMap(\.self), dialect: dialect)
            merged += whole == nil ? 0 : 1
            let results = (
                left: pieces.map(shape), common: common.map(shape), walls: walls?.map(shape), whole: whole.map(shape)
            )
            for result in results.left + [results.common, results.whole].compactMap(\.self) + (results.walls ?? []) {
                try #require(result.problem == nil && result.unusedFaces.isEmpty, "pair \(pair)")
            }
            for _ in 0..<150 {
                let spot = MapPoint(
                    .random(in: -90...160, using: &random), .random(in: -90...160, using: &random),
                    .random(in: -90...160, using: &random))
                let depths = shapes.map { depth(spot, $0) }
                guard abs(depths[0]) > margin, abs(depths[1]) > margin else { continue }
                let isIn = depths.map { $0 > 0 }
                #expect(results.left.count { depth(spot, $0) > 0 } == (isIn[0] && !isIn[1] ? 1 : 0), "pair \(pair)")
                #expect((results.common.map { depth(spot, $0) > 0 } ?? false) == (isIn[0] && isIn[1]), "pair \(pair)")
                if let whole = results.whole { #expect((depth(spot, whole) > 0) == isIn[0], "pair \(pair)") }
                guard let walls = results.walls, abs(depths[0] - 4) > margin else { continue }
                #expect(walls.count { depth(spot, $0) > 0 } == (isIn[0] && depths[0] < 4 ? 1 : 0), "pair \(pair)")
            }
            guard dialect.hasWholePoints else { continue }
            for made in pieces + (walls ?? []) + [common, whole].compactMap(\.self) {
                #expect(made.faces.allSatisfy { $0.points.isWhole }, "pair \(pair)")
            }
        }
        print("T5.6 \(game): \(subtracted) subtracted, \(shared) shared, \(hollowed) hollowed, \(merged) merged")
        #expect(subtracted > 150 && shared == subtracted && hollowed > 200)
        #expect(merged > (dialect.hasWholePoints ? 50 : 245))
    }
}
