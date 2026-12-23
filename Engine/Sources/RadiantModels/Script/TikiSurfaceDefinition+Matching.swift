// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `tiki.cpp` `TikiSurfaceMatches`
import RadiantFoundation

extension TikiSurfaceDefinition {
    /// Returns `true` if a surface line's name applies to a model surface; otherwise, `false`.
    ///
    /// The name matches if it is `all`, the surface's own name in any case, or has a `*` after its first
    /// character, which takes every surface that starts with the text before the `*` (`vmama_base.tik`'s
    /// `leg*`, as retail's loader read it). A leading `*` is a plain name.
    ///
    /// ```swift
    /// TikiSurfaceDefinition.matches(pattern: "leg*", surface: "LEG_left2")  // true
    /// ```
    ///
    /// - Parameters:
    ///   - pattern: The name on the surface line.
    ///   - surface: The name of a surface of the model.
    /// - Returns: `true` if the line applies.
    public static func matches(pattern: String, surface: String) -> Bool {
        let wanted = pattern.lowercasedASCII.gameBytes
        let have = surface.lowercasedASCII.gameBytes
        if wanted == Array("all".utf8) { return true }
        if let star = wanted.firstIndex(of: UInt8(ascii: "*")), star > 0 {
            return have.count >= star && have.starts(with: wanted[..<star])
        }
        return wanted == have
    }

    /// Returns `true` if this line applies to a model surface; otherwise, `false`.
    ///
    /// - Parameter surface: The name of a surface of the model.
    /// - Returns: `true` if the line applies.
    public func matches(surface: String) -> Bool {
        Self.matches(pattern: name, surface: surface)
    }
}
