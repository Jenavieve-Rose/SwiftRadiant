// SPDX-License-Identifier: GPL-2.0-or-later

/// Lines over the scene that belong to no object, such as the trail of a leak.
///
/// They are seen through everything, fainter where something is in front of them.
///
/// ```swift
/// renderer.guides = [SceneGuide(paths: [trail], color: [1, 0.2, 0.2])]
/// ```
public struct SceneGuide: Equatable, Sendable {
    /// The points that each line goes through.
    public let paths: [[SIMD3<Double>]]

    /// Whether a line goes on from its last point to its first.
    public let isClosed: Bool

    /// The colour, red first, each part from 0 to 1.
    public let color: SIMD3<Float>

    /// How strong the lines are, from 0 to 1.
    public let strength: Float

    /// Creates a guide.
    ///
    /// - Parameters:
    ///   - paths: The points that each line goes through.
    ///   - isClosed: Whether a line goes on from its last point to its first.
    ///   - color: The colour, red first, each part from 0 to 1.
    ///   - strength: How strong the lines are, from 0 to 1.
    public init(paths: [[SIMD3<Double>]], isClosed: Bool = false, color: SIMD3<Float>, strength: Float = 1) {
        (self.paths, self.isClosed, self.color, self.strength) = (paths, isClosed, color, strength)
    }

    /// Returns the lines for the GPU.
    ///
    /// - Parameter object: The position of the guide's state among the objects' states.
    /// - Returns: The lines.
    func lines(object: UInt32) -> [SceneLine] {
        paths.flatMap { path in
            let pairs = zip(path, path.dropFirst()).map { SceneLine($0, $1, object: object) }
            guard isClosed, path.count > 2, let first = path.first, let last = path.last else { return pairs }
            return pairs + [SceneLine(last, first, object: object)]
        }
    }
}
