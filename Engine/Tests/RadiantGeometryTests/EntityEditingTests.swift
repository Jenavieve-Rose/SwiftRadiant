// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// Moving and turning entities (4.1a).
@Suite("Entity editing")
struct EntityEditingTests {
    /// Changes an entity with some keys.
    ///
    /// - Parameters:
    ///   - keys: The keys and values.
    ///   - change: The change.
    /// - Returns: The keys and values afterward.
    /// - Throws: An error for a value that a map can't hold.
    private func changed(_ keys: KeyValuePairs<String, String>, by change: MapTransform) throws -> [String: String] {
        var entity = MapDocument.Entity(pairs: keys.map { MapDocument.Pair(key: $0.key, value: $0.value) })
        try entity.transform(by: change)
        return Dictionary(uniqueKeysWithValues: entity.pairs.map { ($0.key, $0.value) })
    }

    @Test("A move changes the origin only, and an entity without one stays as it is")
    func moves() throws {
        let move = MapTransform.move(by: [8, 0, -0.5])
        #expect(
            try changed(["origin": "0 8 16", "angle": "90"], by: move) == ["origin": "8 8 15.5", "angle": "90"])
        #expect(try changed(["classname": "worldspawn"], by: move) == ["classname": "worldspawn"])
    }

    @Test("A turn about the vertical turns the angle, and up and down stay so")
    func angle() throws {
        let turn = MapTransform.turn(.z, degrees: 90, about: .zero)
        #expect(try changed(["origin": "64 0 0", "angle": "315"], by: turn) == ["origin": "0 64 0", "angle": "45"])
        #expect(try changed(["angle": "-1"], by: turn) == ["angle": "-1"])
        #expect(try changed(["angle": "-2"], by: turn) == ["angle": "-2"])
        #expect(try changed(["angles": "10 20 30"], by: turn) == ["angles": "10 110 30"])
    }

    @Test("A turn that tips an entity over gives it three angles, or up or down")
    func tipping() throws {
        // Looking along x and turned about y by −90 degrees, it looks up.
        #expect(try changed(["angle": "0"], by: .turn(.y, degrees: -90, about: .zero)) == ["angle": "-1"])
        #expect(try changed(["angle": "0"], by: .turn(.y, degrees: 30, about: .zero)) == ["angles": "30 0 0"])
    }

    @Test("A flip mirrors the direction, and a scale leaves it")
    func flips() throws {
        #expect(try changed(["angle": "30"], by: .flip(.x, about: .zero)) == ["angle": "150"])
        #expect(try changed(["angle": "30"], by: .scale(by: [2, 1, 1], about: .zero)) == ["angle": "30"])
    }

    @Test("Any turn leaves the entity looking where the turn takes it")
    func anyTurn() throws {
        for (axis, degrees) in [(MapAxis.x, 40.0), (.y, 75), (.z, 200), (.y, -120)] {
            let turn = MapTransform.turn(axis, degrees: degrees, about: .zero)
            var entity = MapDocument.Entity(pairs: [.init(key: "angles", value: "12 34 56")])
            let before = try #require(EntityAngles(of: entity)).axes
            try entity.transform(by: turn)
            let after = try #require(EntityAngles(of: entity)).axes
            for (old, new) in zip(before, after) { #expect((turn(old) - new).length < 1e-4) }
        }
    }
}
