// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGeometry
import RadiantImages
import RadiantMap
import Testing

@testable import RadiantRenderer

/// Small maps to draw, and the pictures that go on them.
enum SceneSamples {
    /// The side of the pictures that frames are drawn to.
    static let side = 128

    /// Makes a face from three points of its plane, clockwise when seen from outside.
    ///
    /// - Parameters:
    ///   - points: The points.
    ///   - texture: The texture's name.
    /// - Returns: The face.
    static func face(_ points: [MapPoint], texture: String) -> MapDocument.Face {
        MapDocument.Face(
            points: MapPlanePoints(points[0], points[1], points[2]), texture: texture,
            projection: .standard(MapTextureProjection(shift: .zero, rotation: 0, scale: .one)))
    }

    /// Makes a brush that fills a box.
    ///
    /// - Parameters:
    ///   - low: The corner with the smallest coordinates.
    ///   - high: The corner with the largest coordinates.
    ///   - texture: The texture on every side.
    /// - Returns: The brush.
    static func box(_ low: MapPoint, _ high: MapPoint, texture: String) -> MapDocument.Primitive {
        let points: [[MapPoint]] = [
            [[low.x, high.y, high.z], [high.x, high.y, high.z], [high.x, low.y, high.z]],
            [[high.x, low.y, low.z], [high.x, high.y, low.z], [low.x, high.y, low.z]],
            [[high.x, low.y, high.z], [high.x, high.y, high.z], [high.x, high.y, low.z]],
            [[low.x, high.y, low.z], [low.x, high.y, high.z], [low.x, low.y, high.z]],
            [[high.x, high.y, low.z], [high.x, high.y, high.z], [low.x, high.y, high.z]],
            [[low.x, low.y, high.z], [high.x, low.y, high.z], [high.x, low.y, low.z]],
        ]
        return .brush(MapDocument.Brush(faces: points.map { face($0, texture: texture) }))
    }

    /// Makes a picture of one colour.
    ///
    /// - Parameters:
    ///   - color: The red, green, blue and alpha.
    ///   - side: The width and height.
    /// - Returns: The picture.
    static func plain(_ color: [UInt8], side: Int = 16) -> RGBAImage {
        let pixels = Array(repeating: color, count: side * side).flatMap(\.self)
        return RGBAImage(width: side, height: side, hasAlpha: color[3] < 255, pixels: pixels)
    }

    /// Makes a picture whose left half has one colour and whose right half another.
    ///
    /// - Parameters:
    ///   - left: The left half's red, green, blue and alpha.
    ///   - right: The right half's.
    /// - Returns: The picture, 64 pixels wide and high.
    static func halves(_ left: [UInt8], _ right: [UInt8]) -> RGBAImage {
        let row = Array(repeating: left, count: 32) + Array(repeating: right, count: 32)
        let pixels = Array(repeating: row.flatMap(\.self), count: 64).flatMap(\.self)
        return RGBAImage(width: 64, height: 64, hasAlpha: left[3] < 255 || right[3] < 255, pixels: pixels)
    }
}

/// A map, its shapes and a renderer that draws them into memory.
@MainActor
final class SampleScene {
    /// The map.
    var document: MapDocument

    /// The shapes.
    private var shapes = MapShapes()

    /// What turns them into buffers.
    let builder: SceneBuilder

    /// The surface.
    let surface: MemorySurface

    /// The renderer.
    let renderer: ViewportRenderer

    /// Every texture the scene has named.
    private(set) var textures: [String] = []

    /// How the entities look.
    var looks: @Sendable (MapDocument.Entity) -> EntityLook = { _ in EntityLook(box: .empty) }

    /// The last update.
    private(set) var update = SceneUpdate()

    /// Sets a scene up with some brushes in the world.
    ///
    /// - Parameters:
    ///   - primitives: The brushes.
    ///   - images: The pictures by their textures' names.
    ///   - kinds: How textures let see through them.
    ///   - textureOpacity: The opacity of every texture.
    ///   - opacity: Returns how opaque a face is.
    /// - Throws: An error when this Mac can't do it.
    init(
        _ primitives: [MapDocument.Primitive], images: [String: RGBAImage] = [:], kinds: [String: MaterialKind] = [:],
        textureOpacity: Float = 1,
        opacity: @escaping @Sendable (MapDocument.Face) -> Float = { _ in 1 }
    ) async throws {
        document = MapDocument(dialect: .everything)
        let world = try #require(document.world?.id)
        _ = try document.add(primitives, to: world)
        builder = SceneBuilder(opacity: opacity)
        let device = try ViewportRenderer.makeDevice()
        surface = try MemorySurface(device: device, size: SIMD2(SceneSamples.side, SceneSamples.side))
        renderer = try ViewportRenderer(device: device, surface: surface)
        try await follow()
        for (index, name) in textures.enumerated() {
            if let image = images[name] {
                try renderer.setTexture(image, at: index, name: name, opacity: textureOpacity)
            }
        }
        renderer.apply(await builder.setKinds(kinds))
    }

    /// Adds a brush to the world.
    ///
    /// - Parameter primitive: The brush.
    /// - Throws: An error when this Mac can't do it.
    func add(_ primitive: MapDocument.Primitive) throws {
        let world = try #require(document.world?.id)
        _ = try document.add([primitive], to: world)
    }

    /// The world's brushes.
    var primitives: [MapDocument.Primitive] { document.world.map { Array($0.primitives) } ?? [] }

    /// Brings the renderer up to date with ``document``.
    func follow() async throws {
        var current = shapes
        let change = await current.update(to: document, look: looks)
        shapes = current
        update = await builder.update(shapes, change: change)
        textures += update.newTextures
        renderer.apply(update)
    }

    /// Draws one view over the whole surface.
    ///
    /// - Parameters:
    ///   - content: What it shows.
    ///   - theme: The colours.
    /// - Returns: The pixels, blue, green, red and alpha.
    /// - Throws: An error when this Mac can't do it.
    func draw(_ content: ViewDescription.Content, theme: ViewTheme = .standard) throws -> [UInt8] {
        let size = SIMD2<Double>(surface.size)
        try renderer.draw(
            [ViewDescription(content: content, origin: .zero, size: size)], theme: theme, pixelsPerPoint: 1)
        try renderer.finish()
        return surface.pixels
    }

    /// Returns a pixel's red, green and blue.
    ///
    /// - Parameters:
    ///   - pixels: The pixels.
    ///   - x: The column.
    ///   - y: The row from the top.
    /// - Returns: The colour.
    func color(_ pixels: [UInt8], _ x: Int, _ y: Int) -> SIMD3<Int> {
        let start = (y * surface.size.x + x) * 4
        return SIMD3(Int(pixels[start + 2]), Int(pixels[start + 1]), Int(pixels[start]))
    }
}
