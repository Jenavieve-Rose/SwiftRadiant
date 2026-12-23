// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `ResolveTexture` in the reference's `engine/formats/src/shader.cpp`
import RadiantFoundation

/// How the renderer finds the image for a texture a script names.
///
/// It tries the name as given, then with `.ftx`, then with `.tga`: the game ships its textures converted to
/// `.ftx`.
///
/// ```swift
/// TextureReference.resolve("textures/eden/wall.tga", exists: { present.contains($0) })  // "textures/eden/wall.ftx"
/// ```
public enum TextureReference {
    /// Returns the game path of an image for a texture reference.
    ///
    /// - Parameters:
    ///   - reference: The name in a script, with `/` or `\`, with or without an extension.
    ///   - exists: Answers whether a game path is in the data.
    /// - Returns: The path found, with `/`; the reference itself when it names a built-in image (it starts
    ///   with `$` or `*`, such as `$lightmap`); or `nil` when there is none.
    public static func resolve(_ reference: String, exists: (String) -> Bool) -> String? {
        guard let first = reference.gameBytes.first else { return nil }
        if first == UInt8(ascii: "$") || first == UInt8(ascii: "*") { return reference }
        let base = String(gameBytes: reference.gameBytes.map { $0 == UInt8(ascii: "\\") ? UInt8(ascii: "/") : $0 })
        if exists(base) { return base }
        let bytes = base.gameBytes
        let slash = bytes.lastIndex(of: UInt8(ascii: "/"))
        var stem = base
        if let dot = bytes.lastIndex(of: UInt8(ascii: ".")), slash.map({ dot > $0 }) ?? true {
            stem = String(gameBytes: bytes[..<dot])
        }
        return [".ftx", ".tga"].map { stem + $0 }.first(where: exists)
    }
}
