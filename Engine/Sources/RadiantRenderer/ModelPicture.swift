// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
public import RadiantGeometry
public import RadiantImages
import simd

/// Draws small pictures of single models, for lists of them.
///
/// It works without the GPU, so that many can be made at the same time while the map is drawn.
///
/// ```swift
/// let picture = ModelPicture.draw(mesh, size: 128) { name in skins[name] }
/// ```
public enum ModelPicture {
    /// The picture on a part of a model.
    public struct Skin: Sendable {
        /// The picture.
        let image: RGBAImage

        /// How opaque it is all over, from 0 to 1, or `nil` for one that is solid or has holes.
        let opacity: Float?

        /// Whether the picture's own alpha counts.
        let hasHoles: Bool

        /// Creates a skin.
        ///
        /// - Parameters:
        ///   - image: The picture.
        ///   - opacity: How opaque it is all over, or `nil` for one that is solid or has holes.
        ///   - hasHoles: Whether its own alpha makes holes. A game can keep something else in it.
        public init(image: RGBAImage, opacity: Float? = nil, hasHoles: Bool = false) {
            (self.image, self.opacity, self.hasHoles) = (image, opacity, hasHoles)
        }

        /// Returns the colour at a place, as the picture repeats.
        ///
        /// - Parameter place: The place, where 1 is the picture's width and height.
        /// - Returns: Red, green, blue and alpha from 0 to 1.
        func color(at place: SIMD2<Double>) -> SIMD4<Float> {
            guard image.width > 0, image.height > 0, place.x.isFinite, place.y.isFinite else { return .one }
            let part = place - place.rounded(.down)
            let x = min(image.width - 1, Int(part.x * Double(image.width)))
            let y = min(image.height - 1, Int(part.y * Double(image.height)))
            let start = (y * image.width + x) * RGBAImage.bytesPerPixel
            let parts = SIMD4<Float>((0..<4).map { Float(image.pixels[start + $0]) })
            return parts / 255
        }
    }

    /// How many samples each pixel has in both directions.
    private static let samples = 2

    /// Where the viewer stands, seen from a model that looks along the x axis.
    private static let viewer = simd_normalize(SIMD3<Double>(1, -0.7, 0.55))

    /// Draws a model from its front, from the right and a little from above, as large as the picture lets it be.
    ///
    /// - Parameters:
    ///   - mesh: The model.
    ///   - size: The picture's width and height in pixels.
    ///   - skin: Returns the picture for the name that a part of the model gives, or `nil` for a plain grey.
    /// - Returns: The picture, see-through around the model, or `nil` for a model without triangles.
    public static func draw(_ mesh: ModelMesh, size: Int, skin: (String) -> Skin?) -> RGBAImage? {
        let right = simd_normalize(simd_cross([0, 0, 1], viewer))
        let up = simd_cross(viewer, right)
        let light = simd_normalize(viewer + [0, 0, 0.7])
        var (low, high) = (SIMD2<Double>(repeating: .infinity), SIMD2<Double>(repeating: -.infinity))
        for vertex in mesh.surfaces.lazy.flatMap(\.vertices) {
            let place = SIMD2(simd_dot(vertex.position, right), -simd_dot(vertex.position, up))
            guard place.x.isFinite, place.y.isFinite else { continue }
            (low, high) = (pointwiseMin(low, place), pointwiseMax(high, place))
        }
        let extent = max(high.x - low.x, high.y - low.y)
        guard size > 0, extent.isFinite, extent > 0 else { return nil }
        let side = size * samples
        let scale = Double(side) * 0.94 / extent
        let offset = SIMD2(repeating: Double(side) / 2) - (low + high) / 2 * scale
        var canvas = Canvas(side: side)
        let surfaces = mesh.surfaces.map { ($0, $0.texture.flatMap(skin)) }
        // What can be seen through needs what is behind it first.
        for (surface, skin) in surfaces.filter({ $0.1?.opacity == nil }) + surfaces.filter({ $0.1?.opacity != nil }) {
            let corners = surface.vertices.map { vertex in
                let flat = SIMD2(simd_dot(vertex.position, right), -simd_dot(vertex.position, up)) * scale + offset
                let shade = 0.5 + 0.6 * max(0, simd_dot(vertex.normal, light))
                return Corner(
                    place: flat, depth: simd_dot(vertex.position, viewer), shade: shade, texture: vertex.place)
            }
            for first in stride(from: 0, to: surface.indices.count - 2, by: 3) {
                let triangle = (0..<3).map { Int(surface.indices[first + $0]) }
                guard triangle.allSatisfy(corners.indices.contains) else { continue }
                canvas.fill(triangle.map { corners[$0] }, with: skin)
            }
        }
        return canvas.picture(size: size)
    }

    /// A corner of a triangle in the picture.
    private struct Corner {
        /// The place in samples, from the top left.
        let place: SIMD2<Double>

        /// How near it is: more is nearer.
        let depth: Double

        /// How bright it is.
        let shade: Double

        /// The place in the skin.
        let texture: SIMD2<Double>
    }

    /// The samples of a picture.
    private struct Canvas {
        /// The width and height in samples.
        let side: Int

        /// Each sample's red, green, blue and alpha.
        var colors: [SIMD4<Float>]

        /// How near what is in each sample is.
        var depths: [Double]

        /// Creates an empty canvas.
        ///
        /// - Parameter side: The width and height in samples.
        init(side: Int) {
            self.side = side
            colors = Array(repeating: .zero, count: side * side)
            depths = Array(repeating: -.infinity, count: side * side)
        }

        /// Fills a triangle, whichever way it faces.
        ///
        /// - Parameters:
        ///   - corners: The three corners.
        ///   - skin: The picture on it.
        mutating func fill(_ corners: [Corner], with skin: Skin?) {
            let (a, b, c) = (corners[0], corners[1], corners[2])
            let (ab, ac) = (b.place - a.place, c.place - a.place)
            let area = ab.x * ac.y - ab.y * ac.x
            guard area.isFinite, abs(area) > 1e-9 else { return }
            let limit = SIMD2(repeating: Double(side - 1))
            let low = pointwiseMax(.zero, pointwiseMin(a.place, pointwiseMin(b.place, c.place)).rounded(.down))
            let high = pointwiseMin(limit, pointwiseMax(a.place, pointwiseMax(b.place, c.place)).rounded(.up))
            guard low.x <= high.x, low.y <= high.y else { return }
            for y in Int(low.y)...Int(high.y) {
                for x in Int(low.x)...Int(high.x) {
                    let place = SIMD2(Double(x) + 0.5, Double(y) + 0.5) - a.place
                    let second = (place.x * ac.y - place.y * ac.x) / area
                    let third = (ab.x * place.y - ab.y * place.x) / area
                    let first = 1 - second - third
                    guard first >= 0, second >= 0, third >= 0 else { continue }
                    let index = y * side + x
                    let depth = a.depth * first + b.depth * second + c.depth * third
                    guard depth > depths[index] else { continue }
                    let shade = Float(a.shade * first + b.shade * second + c.shade * third)
                    let texture = a.texture * first + b.texture * second + c.texture * third
                    var color = skin?.color(at: texture) ?? [0.6, 0.6, 0.62, 1]
                    let alpha = color.w
                    color = simd_min(color * shade, .one)
                    if let opacity = skin?.opacity {
                        let strength = min(1, max(0, alpha * opacity))
                        color.w = 1
                        // Alpha adds up as the colours mix.
                        let old = colors[index]
                        var mixed = color * strength + old * (1 - strength)
                        mixed.w = strength + old.w * (1 - strength)
                        colors[index] = mixed
                    } else if alpha >= 0.5 || skin?.hasHoles != true {
                        color.w = 1
                        colors[index] = color
                        depths[index] = depth
                    }
                }
            }
        }

        /// Makes the picture out of the samples.
        ///
        /// - Parameter size: Its width and height in pixels.
        /// - Returns: The picture.
        func picture(size: Int) -> RGBAImage {
            var pixels: [UInt8] = []
            pixels.reserveCapacity(size * size * RGBAImage.bytesPerPixel)
            for y in 0..<size {
                for x in 0..<size {
                    var sum = SIMD4<Float>.zero
                    for row in 0..<ModelPicture.samples {
                        let start = (y * ModelPicture.samples + row) * side + x * ModelPicture.samples
                        for column in 0..<ModelPicture.samples { sum += colors[start + column] }
                    }
                    // Colours were added up with their alpha, and a picture keeps the two apart.
                    let alpha = sum.w / Float(ModelPicture.samples * ModelPicture.samples)
                    let color = sum.w > 0 ? sum / sum.w : .zero
                    let bytes = simd_clamp(SIMD4(color.x, color.y, color.z, alpha), .zero, .one) * 255
                    pixels += (0..<4).map { UInt8(bytes[$0].rounded()) }
                }
            }
            return RGBAImage(width: size, height: size, hasAlpha: true, pixels: pixels)
        }
    }
}
