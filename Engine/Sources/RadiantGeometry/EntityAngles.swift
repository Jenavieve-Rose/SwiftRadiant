// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `AngleVectors`, id's qcommon/q_math.c, and `G_SetMovedir`, id's game/g_utils.c, for the angles −1 and −2
import Foundation
public import RadiantMap

/// How an entity is turned, in degrees, as its `angles` or `angle` key says.
public struct EntityAngles: Equatable, Sendable {
    /// How far it looks down.
    public var pitch: Double

    /// How far it is turned to the left from the x axis.
    public var yaw: Double

    /// How far it leans to the right.
    public var roll: Double

    /// Not turned.
    public static let zero = EntityAngles(pitch: 0, yaw: 0, roll: 0)

    /// Creates angles.
    ///
    /// - Parameters:
    ///   - pitch: How far it looks down.
    ///   - yaw: How far it is turned to the left.
    ///   - roll: How far it leans to the right.
    public init(pitch: Double, yaw: Double, roll: Double) {
        self.pitch = pitch
        self.yaw = yaw
        self.roll = roll
    }

    /// Reads an entity's angles, or returns `nil` when it has neither key.
    ///
    /// An `angle` of −1 means up and −2 down. A key that isn't a number counts as 0, as in the games.
    ///
    /// - Parameter entity: The entity.
    public init?(of entity: MapDocument.Entity) {
        if let text = entity.value(forKey: "angles"), !text.isEmpty {
            let numbers = text.split(whereSeparator: \.isWhitespace).map { Double($0).flatMap(Self.finite) ?? 0 }
            let parts = numbers + [0, 0, 0]
            self.init(pitch: parts[0], yaw: parts[1], roll: parts[2])
        } else if let text = entity.value(forKey: "angle"), !text.isEmpty {
            let angle = Double(text).flatMap(Self.finite) ?? 0
            switch angle {
            case -1: self.init(pitch: -90, yaw: 0, roll: 0)
            case -2: self.init(pitch: 90, yaw: 0, roll: 0)
            default: self.init(pitch: 0, yaw: angle, roll: 0)
            }
        } else {
            return nil
        }
    }

    /// Forward, left and up, each one unit long.
    public var axes: [SIMD3<Double>] {
        let turns = [pitch, yaw, roll].map { $0 * .pi / 180 }
        let (sp, sy, sr) = (sin(turns[0]), sin(turns[1]), sin(turns[2]))
        let (cp, cy, cr) = (cos(turns[0]), cos(turns[1]), cos(turns[2]))
        return [
            [cp * cy, cp * sy, -sp],
            [sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, sr * cp],
            [cr * sp * cy + sr * sy, cr * sp * sy - sr * cy, cr * cp],
        ]
    }

    /// Returns a number, or `nil` when it is infinite or not a number.
    ///
    /// - Parameter number: The number.
    /// - Returns: The number.
    private static func finite(_ number: Double) -> Double? { number.isFinite ? number : nil }
}

extension MapDocument.Entity {
    /// The place in the entity's `origin`, or `nil` when it has none that can be read.
    public var origin: MapPoint? {
        guard let words = value(forKey: "origin")?.split(whereSeparator: \.isWhitespace), words.count == 3
        else { return nil }
        let numbers = words.compactMap { Double($0) }
        return numbers.count == 3 && numbers.allSatisfy(\.isFinite)
            ? MapPoint(numbers[0], numbers[1], numbers[2]) : nil
    }
}
