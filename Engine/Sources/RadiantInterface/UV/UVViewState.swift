// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Observation
import RadiantEditor
import simd

/// Where the UV editor looks at a picture, which repeats in every direction.
///
/// Places on the picture are counted in pictures, across and down. Points are counted from the view's upper left corner.
struct UVCamera: Equatable {
    /// The smallest and the largest scale.
    static let scales = 1.0 / 64...64

    /// The space between the box around the wall and the ring, in points.
    private static let ringGap = 14.0

    /// The smallest radius of the ring, in points.
    private static let leastRadius = 34.0

    /// The place in the middle of the view.
    var center = SIMD2(0.5, 0.5)

    /// The points for each pixel of the picture.
    var scale = 1.0

    /// The picture's width and height in pixels.
    var pictureSize = SIMD2(64.0, 64.0)

    /// The size of a whole picture in points.
    var tile: SIMD2<Double> { pictureSize * scale }

    /// Returns where a place on the picture is seen.
    ///
    /// - Parameters:
    ///   - place: The place.
    ///   - size: The view's size.
    /// - Returns: The point.
    func point(of place: SIMD2<Double>, in size: CGSize) -> CGPoint {
        let way = (place - center) * tile
        return CGPoint(x: size.width / 2 + way.x, y: size.height / 2 + way.y)
    }

    /// Returns the place on the picture that is seen at a point.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - size: The view's size.
    /// - Returns: The place.
    func place(at point: CGPoint, in size: CGSize) -> SIMD2<Double> {
        center + SIMD2(point.x - size.width / 2, point.y - size.height / 2) / tile
    }

    /// Returns the radius of the ring around a wall.
    ///
    /// - Parameter outline: Where the wall lies.
    /// - Returns: The radius in points.
    func ringRadius(of outline: TextureOutline) -> Double {
        max(Self.leastRadius, simd_length((outline.high - outline.low) * tile) / 2 + Self.ringGap)
    }

    /// Looks at a wall, so that the ring around it just fits.
    ///
    /// - Parameters:
    ///   - outline: Where the wall lies.
    ///   - size: The view's size.
    mutating func frame(_ outline: TextureOutline, in size: CGSize) {
        pictureSize = outline.pictureSize
        center = outline.center
        let room = min(size.width, size.height) / 2 - Self.ringGap - 8
        let length = simd_length((outline.high - outline.low) * pictureSize) / 2
        guard room > 0, length > 0 else { return }
        scale = min(max(room / length, Self.scales.lowerBound), Self.scales.upperBound)
    }

    /// Comes nearer or goes back.
    ///
    /// - Parameters:
    ///   - factor: How many times larger the picture is seen.
    ///   - point: The point whose place stays where it is.
    ///   - size: The view's size.
    mutating func zoom(by factor: Double, around point: CGPoint, in size: CGSize) {
        let old = place(at: point, in: size)
        scale = min(max(scale * factor, Self.scales.lowerBound), Self.scales.upperBound)
        center += old - place(at: point, in: size)
    }
}

/// How the UV editor shows a picture, and what can be taken hold of there.
@MainActor
@Observable
final class UVViewState {
    /// The numbers of parts that the grid can divide a picture into.
    static let gridParts = [1, 2, 4, 8, 16, 32]

    /// How far from a handle's middle or the ring a press still takes it, in points.
    private static let reach = 9.0

    /// The least length of a side in points for it to have a handle in its middle.
    private static let leastSide = 44.0

    /// Where it looks.
    var camera = UVCamera()

    /// The number of parts that the grid divides a picture into.
    var parts = 8

    /// The distance between two lines of the grid, in pictures.
    var grid: Double { 1 / Double(parts) }

    /// Returns the handles on the box around a wall.
    ///
    /// - Parameters:
    ///   - outline: Where the wall lies.
    ///   - size: The view's size.
    /// - Returns: Each handle's direction and point. A short side has none in its middle.
    func handles(of outline: TextureOutline, in size: CGSize) -> [(toward: SIMD2<Double>, point: CGPoint)] {
        let lengths = (outline.high - outline.low) * camera.tile
        var found: [(SIMD2<Double>, CGPoint)] = []
        for y in [-1.0, 0, 1] {
            for x in [-1.0, 0, 1] where x != 0 || y != 0 {
                if x == 0, lengths.x < Self.leastSide { continue }
                if y == 0, lengths.y < Self.leastSide { continue }
                let toward = SIMD2(x, y)
                let place = outline.center + toward * (outline.high - outline.low) / 2
                found.append((toward, camera.point(of: place, in: size)))
            }
        }
        return found
    }

    /// Returns what a press takes hold of.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - outline: Where the wall lies.
    ///   - size: The view's size.
    /// - Returns: The handle, or `nil` beside the wall.
    func handle(at point: CGPoint, of outline: TextureOutline, in size: CGSize) -> TextureHandle? {
        let near = handles(of: outline, in: size).map { ($0.toward, hypot($0.point.x - point.x, $0.point.y - point.y)) }
        if let (toward, distance) = near.min(by: { $0.1 < $1.1 }), distance <= Self.reach { return .edge(toward) }
        let middle = camera.point(of: outline.center, in: size)
        let away = hypot(point.x - middle.x, point.y - middle.y)
        if abs(away - camera.ringRadius(of: outline)) <= Self.reach { return .ring }
        let place = camera.place(at: point, in: size)
        return all(place .>= outline.low) && all(place .<= outline.high) ? .inside : nil
    }
}
