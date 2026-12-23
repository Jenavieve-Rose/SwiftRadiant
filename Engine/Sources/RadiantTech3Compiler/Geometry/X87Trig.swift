// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the `fsin` and `fcos` instructions of the x87 unit Ritual's compiler ran its `sin` and `cos` on
import Foundation

/// The sine and cosine of Ritual's Windows build, which takes them from the x87 unit.
///
/// The x87 unit reduces an argument by its own π, which has 66 bits: ⌊π·2⁶⁴⌋/2⁶⁴, a little less than π. So
/// `sin(π)` there is 1.2246063538223773e-16, not the 1.2246467991473532e-16 of a correctly rounded `sin`, and a
/// baked model's normals carry that: every normal of the static models in `homes2evil.bsp` and `swamp1.bsp` is
/// Ritual's to the bit only with this reduction.
enum X87Trig {
    /// The `double` nearest π.
    private static let piHigh = Double.pi

    /// The x87 unit's π less ``piHigh``, exactly.
    private static let piLow = 1.2246063538223773e-16

    /// The sine of an angle, as the x87 unit gives it.
    ///
    /// - Parameter angle: The angle in radians.
    /// - Returns: The sine.
    static func sin(_ angle: Double) -> Double {
        let turns = (angle / (piHigh + piLow)).rounded(.toNearestOrEven)
        let remainder = reduced(angle, by: turns)
        let value = Foundation.sin(remainder)
        return Int(turns) % 2 == 0 ? value : -value
    }

    /// The cosine of an angle, as the x87 unit gives it: the sine a quarter turn on.
    ///
    /// - Parameter angle: The angle in radians.
    /// - Returns: The cosine.
    static func cos(_ angle: Double) -> Double {
        let turns = ((angle - (piHigh + piLow) / 2) / (piHigh + piLow)).rounded(.toNearestOrEven)
        let remainder = reduced(angle, by: turns + 0.5)
        let value = Foundation.sin(remainder)
        return Int(turns) % 2 == 0 ? -value : value
    }

    /// The angle less a multiple of the x87 unit's π.
    ///
    /// - Parameters:
    ///   - angle: The angle.
    ///   - multiple: How many times π to take off, a whole or half number.
    /// - Returns: The remainder.
    private static func reduced(_ angle: Double, by multiple: Double) -> Double {
        // The fused step takes the multiple of `piHigh` off exactly before it rounds.
        angle.addingProduct(-multiple, piHigh) - multiple * piLow
    }
}
