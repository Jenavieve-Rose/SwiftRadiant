// SPDX-License-Identifier: GPL-2.0-or-later

/// Random numbers that are the same on every run (Vigna's SplitMix64).
///
/// ```swift
/// var random = SeededRandom(seed: 1)
/// let dice = Int.random(in: 1...6, using: &random)
/// ```
public struct SeededRandom: RandomNumberGenerator, Sendable {
    /// The state.
    private var state: UInt64

    /// Creates a row of numbers.
    ///
    /// - Parameter seed: A number that chooses the row.
    public init(seed: UInt64) { state = seed }

    /// Returns the next number.
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
