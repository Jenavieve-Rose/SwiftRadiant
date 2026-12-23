// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// Where textures lie on faces (T3.4).
@Suite("Texture placement")
struct TexturePlacementTests {
    /// Places a point on a 64 by 128 texture.
    ///
    /// - Parameters:
    ///   - projection: How the texture lies.
    ///   - normal: The direction the face looks in.
    ///   - point: The point.
    ///   - dialect: How the numbers are read.
    /// - Returns: The place.
    private func place(
        _ projection: MapFaceProjection, normal: SIMD3<Double>, at point: MapPoint,
        dialect: MapDialect = ShapeSamples.dialect
    ) -> SIMD2<Double> {
        TexturePlacement(projection, on: FacePlane(normal: normal, distance: 0), dialect: dialect)
            .coordinate(at: point, pictureSize: [64, 128])
    }

    @Test("A plain texture runs along the two axes the face looks at least")
    func plain() {
        let plain = MapFaceProjection.standard(MapTextureProjection(shift: .zero, rotation: 0, scale: .one))
        #expect(place(plain, normal: [0, 0, 1], at: [64, 128, 7]) == [1, -1])
        #expect(place(plain, normal: [0, 0, -1], at: [64, 128, 7]) == [1, -1])
        #expect(place(plain, normal: [1, 0, 0], at: [7, 64, 128]) == [1, -1])
        #expect(place(plain, normal: [0, -1, 0], at: [64, 7, 128]) == [1, -1])
        // A face at 45 degrees between floor and wall takes the floor's axes.
        let slope = 0.5.squareRoot()
        #expect(place(plain, normal: [slope, 0, slope], at: [64, 128, 7]) == [1, -1])
        #expect(place(plain, normal: [slope, slope, 0], at: [7, 64, 128]) == [1, -1])
    }

    @Test("Shift, rotation and scale apply as in the compilers, and a scale of 0 is 1")
    func standard() {
        let turned = MapFaceProjection.standard(MapTextureProjection(shift: [32, 64], rotation: 90, scale: [2, 0]))
        // Turned by 90 degrees the columns run along y. They are twice as wide and start half a picture on.
        #expect(place(turned, normal: [0, 0, 1], at: [0, 64, 0]) == [1, 0.5])
        #expect(place(turned, normal: [0, 0, 1], at: [128, 0, 0]) == [0.5, 1.5])
    }

    @Test("Fractions are dropped only for the games whose compiler drops them")
    func fractions() {
        let projection = MapFaceProjection.standard(
            MapTextureProjection(shift: [-32.9, 0], rotation: 90.7, scale: .one))
        let whole = MapDialect(
            formats: [.standard], comments: .slashes, hasWholeShifts: true, hasWholeRotation: true)
        #expect(place(projection, normal: [0, 0, 1], at: .zero, dialect: whole).x == -0.5)
        #expect(place(projection, normal: [0, 0, 1], at: [0, 64, 0], dialect: whole).x == 0.5)
        #expect(place(projection, normal: [0, 0, 1], at: .zero).x == -32.9 / 64)
    }

    @Test("Valve's axes are used as they are")
    func valve() {
        let projection = MapFaceProjection.valve(
            MapValveProjection(
                horizontal: [0, 1, 0], vertical: [0, 0, -1], shift: [16, 0], rotation: 45, scale: [0.5, 1]))
        #expect(place(projection, normal: [0, 0, 1], at: [9, 24, -64]) == [1, 0.5])
    }

    @Test("A brush primitive's matrix counts along the face and gives parts of the picture")
    func primitive() {
        let projection = MapFaceProjection.primitive(MapTextureMatrix(s: [0.01, 0, 0.5], t: [0, 0.02, 0]))
        // On a wall looking along x, across is y and down is −z.
        let wall = place(projection, normal: [1, 0, 0], at: [7, 100, -100])
        #expect(abs(wall.x - 1.5) < 1e-12 && abs(wall.y - 2) < 1e-12)
        // On a floor id's arc tangent gives across = y and down = x.
        let floor = place(projection, normal: [0, 0, 1], at: [100, 100, 7])
        #expect(abs(floor.x - 1.5) < 1e-12 && abs(floor.y - 2) < 1e-12)
    }
}
