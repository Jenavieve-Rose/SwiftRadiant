// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_RotateAxis, id's q3radiant/SELECT.CPP, which turns an entity's `angle`
import Foundation
public import RadiantMap

extension MapDocument.Entity {
    /// Moves and turns the entity: its `origin`, and its `angle` or `angles`.
    ///
    /// The brushes and patches it owns aren't changed. A key it doesn't have isn't added, except that `angle` gives way
    /// to `angles` when the entity is tipped over. A change of size or a slant leaves the direction alone.
    ///
    /// - Parameter change: The change.
    /// - Throws: ``MapEditError`` never, in practice: a number can always be written.
    public mutating func transform(by change: MapTransform) throws(MapEditError) {
        if let origin { try setValue(Self.text(change(origin)), forKey: "origin") }
        guard change.isRigid, !change.isMove, let old = EntityAngles(of: self) else { return }
        var axes = old.axes.map { change.turned($0) }
        // A mirror image has its left on the right.
        if change.isMirrored { axes[1] = -axes[1] }
        let new = EntityAngles(axes: axes)
        if let text = value(forKey: "angles"), !text.isEmpty {
            try setValue(Self.text(MapPoint(new.pitch, new.yaw, new.roll)), forKey: "angles")
        } else if abs(axes[0].z) > 1 - 1e-9 {
            try setValue(axes[0].z > 0 ? "-1" : "-2", forKey: "angle")
        } else if new.pitch == 0 && new.roll == 0 {
            try setValue(Self.text(new.yaw), forKey: "angle")
        } else {
            try setValue(nil, forKey: "angle")
            try setValue(Self.text(MapPoint(new.pitch, new.yaw, new.roll)), forKey: "angles")
        }
    }

    /// Returns three numbers as a key's value.
    ///
    /// - Parameter point: The numbers.
    /// - Returns: The text.
    private static func text(_ point: MapPoint) -> String {
        [point.x, point.y, point.z].map { text($0) }.joined(separator: " ")
    }

    /// Returns a number's text, with three decimals at most.
    ///
    /// - Parameter number: The number.
    /// - Returns: The text, without a point for a whole number.
    private static func text(_ number: Double) -> String {
        let tidy = (number * 1000).rounded() / 1000 + 0
        return Int(exactly: tidy).map(String.init) ?? "\(tidy)"
    }
}

extension EntityAngles {
    /// Creates the angles that turn an entity to three directions.
    ///
    /// - Parameter axes: Forward, left and up, at right angles to each other.
    init(axes: [SIMD3<Double>]) {
        let degrees = { (radians: Double) in (radians * 180 / .pi * 1000).rounded() / 1000 + 0 }
        let (forward, left, up) = (axes[0], axes[1], axes[2])
        let pitch = degrees(asin(min(1, max(-1, -forward.z))))
        // Looking straight up or down, a turn and a lean are the same. It counts as a turn.
        let isUpright = abs(forward.z) > 1 - 1e-9
        let yaw = degrees(isUpright ? atan2(-left.x, left.y) : atan2(forward.y, forward.x))
        let roll = isUpright ? 0 : degrees(atan2(left.z, up.z))
        self.init(pitch: pitch, yaw: yaw < 0 ? yaw + 360 : yaw, roll: roll)
    }
}
