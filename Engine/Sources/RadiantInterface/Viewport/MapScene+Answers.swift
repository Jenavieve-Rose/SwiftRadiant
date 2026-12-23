// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import RadiantGames
import RadiantGeometry
import RadiantRenderer
import simd

extension MapScene {
    /// Returns the picture of a texture for a list.
    ///
    /// - Parameter name: The texture's name, as a face has it.
    /// - Returns: The picture, or `nil` when the game has no such texture.
    func picture(ofTexture name: String) async -> CGImage? {
        guard let texture = await assets?.textures([name]).first.flatMap(\.self) else { return nil }
        return CGImage.make(from: texture.image)
    }

    /// Draws a picture of the map for the start panel.
    ///
    /// - Parameter camera: The viewer.
    /// - Returns: The picture, or `nil` when it can't be drawn.
    func picture(from camera: PerspectiveCamera) -> CGImage? {
        guard hasShapes, problem == nil else { return nil }
        let picture = try? renderer.picture(of: .solid(camera, .textured), size: SIMD2(640, 400), theme: .standard)
        return picture.flatMap { CGImage.make(from: $0) }
    }

    /// Returns what is under a line through the map, the nearest first.
    ///
    /// - Parameters:
    ///   - ray: The line.
    ///   - showsHelpers: Whether triggers and the like are shown, so that they can be found.
    /// - Returns: What can be selected along it.
    func picks(along ray: PickRay, helpers showsHelpers: Bool) -> [Pick] {
        shapes.picks(along: ray) { shape in
            !hidden.contains(shape.id) && !locked.contains(shape.id) && (showsHelpers || !helpers.contains(shape.id))
        }
    }

    /// Returns what is under a place in a flat view, the nearest first.
    ///
    /// - Parameters:
    ///   - point: The place in the map: to the right, and up.
    ///   - axis: The view.
    ///   - reach: How far from a line counts as on it, in the map's units.
    /// - Returns: What can be selected there.
    func picks(at point: SIMD2<Double>, in axis: FlatAxis, reach: Double) -> [Pick] {
        shapes.picks(at: point, in: axis, reach: reach) { !hidden.contains($0.id) && !locked.contains($0.id) }
    }
}
