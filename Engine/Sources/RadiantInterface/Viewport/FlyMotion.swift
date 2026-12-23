// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantRenderer
import simd

/// Moves the 3D view's viewer while keys are held.
///
/// The speed rises and falls over a few hundredths of a second, so that starting and stopping is smooth at any refresh
/// rate.
struct FlyMotion {
    /// A direction to fly in.
    enum Direction: Hashable {
        /// The direction the viewer looks in.
        case forward

        /// The opposite one.
        case back

        /// To the viewer's left.
        case left

        /// To the viewer's right.
        case right

        /// Up in the map.
        case up

        /// Down in the map.
        case down
    }

    /// The speed in the map's units a second.
    static let speed = 480.0

    /// What Shift multiplies the speed by.
    static let fastFactor = 3.0

    /// How long the speed takes to get most of the way to a new one, in seconds.
    private static let ease = 0.05

    /// The directions whose keys are held.
    var directions: Set<Direction> = []

    /// A Boolean value that indicates whether Shift is held.
    var isFast = false

    /// The current velocity.
    private var velocity = SIMD3<Double>.zero

    /// A Boolean value that indicates whether the viewer is moving or about to.
    var isMoving: Bool { !directions.isEmpty || velocity != .zero }

    /// Stops at once and lets go of every key.
    mutating func stop() { self = FlyMotion() }

    /// Moves a viewer.
    ///
    /// - Parameters:
    ///   - camera: The viewer.
    ///   - seconds: How much time has passed.
    mutating func move(_ camera: inout PerspectiveCamera, seconds: Double) {
        let steps: [(Direction, SIMD3<Double>)] = [
            (.forward, camera.forward), (.back, -camera.forward), (.right, camera.right), (.left, -camera.right),
            (.up, [0, 0, 1]), (.down, [0, 0, -1]),
        ]
        var wanted = steps.reduce(SIMD3<Double>.zero) { directions.contains($1.0) ? $0 + $1.1 : $0 }
        let length = simd_length(wanted)
        if length > 1e-6 { wanted *= Self.speed * (isFast ? Self.fastFactor : 1) / length } else { wanted = .zero }
        // The place is the exact integral of a speed that eases, so it doesn't depend on the number of steps.
        let left = exp(-seconds / Self.ease)
        camera.position += wanted * seconds + (velocity - wanted) * Self.ease * (1 - left)
        velocity = wanted + (velocity - wanted) * left
        if wanted == .zero, simd_length(velocity) < 0.5 { velocity = .zero }
    }
}
