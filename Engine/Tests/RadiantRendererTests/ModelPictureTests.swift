// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGeometry
import RadiantImages
import Testing

@testable import RadiantRenderer

/// The small pictures of models (4.3c).
@Suite("Pictures of models")
struct ModelPictureTests {
    /// Returns a square that faces the x axis.
    ///
    /// - Parameters:
    ///   - x: Where it is.
    ///   - half: Half its width.
    ///   - texture: Its texture.
    /// - Returns: The square.
    private func square(x: Double, half: Double, texture: String) -> ModelMesh.Surface {
        let places: [SIMD2<Double>] = [[-1, -1], [1, -1], [1, 1], [-1, 1]]
        return ModelMesh.Surface(
            texture: texture,
            vertices: places.map {
                ModelMesh.Vertex(position: [x, $0.x * half, $0.y * half], normal: [1, 0, 0], place: ($0 + 1) / 2)
            }, indices: [0, 1, 2, 0, 2, 3])
    }

    /// Returns a pixel of a picture.
    ///
    /// - Parameters:
    ///   - picture: The picture.
    ///   - x: The column.
    ///   - y: The row.
    /// - Returns: Red, green, blue and alpha.
    private func pixel(_ picture: RGBAImage, _ x: Int, _ y: Int) -> [Int] {
        (0..<4).map { Int(picture.pixels[(y * picture.width + x) * 4 + $0]) }
    }

    @Test("What is nearer hides what is behind it, in either order, and nothing is drawn around the model")
    func depth() throws {
        let red = ModelPicture.Skin(image: RGBAImage(width: 1, height: 1, hasAlpha: false, pixels: [200, 0, 0, 255]))
        let blue = ModelPicture.Skin(image: RGBAImage(width: 1, height: 1, hasAlpha: false, pixels: [0, 0, 200, 255]))
        let parts = [square(x: 0, half: 10, texture: "red"), square(x: 1, half: 5, texture: "blue")]
        for surfaces in [parts, parts.reversed()] {
            let picture = try #require(
                ModelPicture.draw(ModelMesh(surfaces: surfaces), size: 64) { $0 == "red" ? red : blue })
            #expect(picture.width == 64 && picture.height == 64)
            let middle = pixel(picture, 32, 32)
            #expect(middle[2] > 100 && middle[0] == 0 && middle[3] == 255)
            #expect(pixel(picture, 0, 0)[3] == 0)
            #expect(picture.pixels.indices.contains { $0 % 4 == 0 && picture.pixels[$0] > 100 }, "Red shows around it")
        }
    }

    @Test("Holes stay open, see-through parts mix, and a model without size has no picture")
    func seeThrough() throws {
        let hole = ModelPicture.Skin(
            image: RGBAImage(width: 1, height: 1, hasAlpha: true, pixels: [9, 9, 9, 0]), hasHoles: true)
        let glass = ModelPicture.Skin(
            image: RGBAImage(width: 1, height: 1, hasAlpha: true, pixels: [255, 255, 255, 255]), opacity: 0.5)
        let mesh = ModelMesh(surfaces: [square(x: 0, half: 10, texture: "a")])
        #expect(try #require(ModelPicture.draw(mesh, size: 32) { _ in hole }).pixels.allSatisfy { $0 == 0 })
        let picture = try #require(ModelPicture.draw(mesh, size: 32) { _ in glass })
        #expect(abs(pixel(picture, 16, 16)[3] - 128) <= 1)
        #expect(pixel(try #require(ModelPicture.draw(mesh, size: 32) { _ in nil }), 16, 16)[3] == 255)
        #expect(ModelPicture.draw(ModelMesh(surfaces: []), size: 32) { _ in nil } == nil)
        let broken = ModelMesh.Surface(
            texture: nil, vertices: [.init(position: [.nan, 0, 0], normal: .zero, place: .zero)], indices: [0, 1, 2])
        #expect(ModelPicture.draw(ModelMesh(surfaces: [broken]), size: 32) { _ in nil } == nil)
    }
}
