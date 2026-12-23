// SPDX-License-Identifier: GPL-2.0-or-later
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// How entities are turned, and where their models are.
@Suite("Entity looks")
struct EntityLookTests {
    /// Returns the angles of an entity with some keys.
    ///
    /// - Parameter keys: The keys and their values.
    /// - Returns: The angles.
    private func angles(_ keys: KeyValuePairs<String, String>) -> EntityAngles? {
        EntityAngles(of: MapDocument.Entity(pairs: keys.map { .init(key: $0.key, value: $0.value) }))
    }

    @Test("angles comes before angle; -1 is up and -2 down; what isn't a number is 0")
    func keys() {
        #expect(angles(["angle": "90"]) == EntityAngles(pitch: 0, yaw: 90, roll: 0))
        #expect(angles(["angle": "90", "angles": "10 20 30"]) == EntityAngles(pitch: 10, yaw: 20, roll: 30))
        #expect(angles(["angles": "10 nan"]) == EntityAngles(pitch: 10, yaw: 0, roll: 0))
        #expect(angles(["angle": "east"]) == .zero)
        #expect(angles(["classname": "light"]) == nil)
        #expect((angles(["angle": "-1"])?.axes[0].z ?? 0) > 0.999)
        #expect((angles(["angle": "-2"])?.axes[0].z ?? 0) < -0.999)
    }

    @Test("A turned and enlarged model is where the game puts it, and its box is around it")
    func placement() {
        let corners: [SIMD3<Double>] = [[8, 0, 0], [0, 4, 0], [0, 0, 2]]
        let mesh = ModelMesh(surfaces: [
            .init(
                texture: nil, vertices: corners.map { .init(position: $0, normal: [1, 0, 0], place: .zero) },
                indices: [0, 1, 2])
        ])
        let turned = EntityAngles(pitch: 0, yaw: 90, roll: 0)
        let model = PlacedModel(mesh: mesh, origin: [100, 0, 0], angles: turned, scale: 2)
        let expected: [MapPoint] = [[100, 16, 0], [92, 0, 0], [100, 0, 4]]
        for (corner, place) in zip(corners, expected) { #expect((model.place(corner) - place).max() < 0.001) }
        #expect((model.turned([1, 0, 0]) - [0, 1, 0]).max() < 0.001)
        #expect((model.box.minimum - [92, 0, 0]).max() < 0.001 && (model.box.maximum - [100, 16, 4]).max() < 0.001)
    }
}
