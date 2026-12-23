// SPDX-License-Identifier: GPL-2.0-or-later

/// One surface or content flag, as the editor shows it.
///
/// In a shader game the name is the shader's `surfaceparm` keyword. In Quake II it is a flag on the face.
///
/// ```swift
/// let isSky = face.surfaceFlags & flag.bits != 0
/// ```
public struct FlagDefinition: Hashable, Identifiable, Sendable {
    /// The flag's one bit.
    public let bits: UInt32

    /// The flag's short name, in lower case.
    public let name: String

    /// What the flag does, in one sentence.
    public let help: String

    /// How opaque a surface with the flag is, from 0 to 1.
    let opacity: Float

    /// The flag's bit, which no other flag of its list has.
    public var id: UInt32 { bits }

    /// Creates a flag.
    ///
    /// - Parameters:
    ///   - bits: The flag's one bit.
    ///   - name: The flag's short name, in lower case.
    ///   - help: What the flag does, in one sentence.
    ///   - opacity: How opaque a surface with it is.
    init(_ bits: UInt32, _ name: String, _ help: String, opacity: Float = 1) {
        self.bits = bits
        self.name = name
        self.help = help
        self.opacity = opacity
    }
}
