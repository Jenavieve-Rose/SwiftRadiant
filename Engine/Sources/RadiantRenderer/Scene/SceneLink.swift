// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: DrawPathLines, id's q3radiant/ENTITY.CPP
import simd

/// A line with an arrow, from an entity to one it acts on.
///
/// ```swift
/// renderer.links = [SceneLink(from: button, to: door)]
/// ```
public struct SceneLink: Equatable, Sendable {
    /// How long the arrow's strokes are, in the map's units.
    private static let arrowLength = 12.0

    /// Where it starts.
    public let start: SIMD3<Double>

    /// Where it ends.
    public let end: SIMD3<Double>

    /// Creates a link.
    ///
    /// - Parameters:
    ///   - start: Where it starts.
    ///   - end: Where it ends.
    public init(from start: SIMD3<Double>, to end: SIMD3<Double>) { (self.start, self.end) = (start, end) }

    /// The line, and the four strokes of the arrow at its middle, two of which are seen from any side.
    var lines: [(start: SIMD3<Double>, end: SIMD3<Double>)] {
        let way = end - start
        let distance = simd_length(way)
        guard distance > 0.001 else { return [] }
        let forward = way / distance
        let across = simd_normalize(simd_cross(forward, abs(forward.z) < 0.9 ? [0, 0, 1] : [1, 0, 0]))
        let size = min(Self.arrowLength, distance / 4)
        let tip = (start + end) / 2 + forward * (size / 2)
        let sides = [across, -across, simd_cross(forward, across), simd_cross(across, forward)]
        return [(start, end)] + sides.map { (tip, tip - forward * size + $0 * (size / 2)) }
    }
}
