// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantShaders

/// How an editor lets see through a texture.
///
/// This is about finding one's way in a map, so it differs from the game: a clip brush, which the game never draws,
/// is shown faintly.
public enum TextureTransparency: Equatable, Sendable {
    /// Not at all.
    case none

    /// Through the holes in its picture.
    case holes

    /// As much as the picture says, times an opacity from 0 to 1.
    case blended(Float)

    /// The opacity of a texture that stands for something the game doesn't show, and of one that adds its light.
    static let faint = TextureTransparency.blended(0.5)

    /// The last parts of the names that games without shaders give to what they don't show.
    private static let helperNames: Set = ["clip", "trigger", "hint", "skip", "origin"]

    /// Returns `true` if a texture without a shader only helps to build; otherwise, `false`.
    ///
    /// - Parameter name: The name in lower case.
    /// - Returns: `true` if its last part is one of the known names.
    static func isHelper(_ name: String) -> Bool {
        name.split(separator: "/").last.map { helperNames.contains(String($0)) } ?? false
    }

    /// Works out how a shader lets see through it.
    ///
    /// Its `qer_trans` comes first, then an `alphaFunc`, then the way its first picture is put on what lies behind.
    ///
    /// - Parameters:
    ///   - shader: The shader, or `nil` for a picture without one, which is solid.
    ///   - hasAlpha: A Boolean value that indicates whether the picture says how opaque it is.
    init(of shader: ShaderDefinition?, hasAlpha: Bool) {
        guard let shader else {
            self = .none
            return
        }
        if let opacity = shader.editorOpacity, opacity < 1 {
            self = .blended(opacity)
        } else if hasAlpha, shader.stages.contains(where: { $0.words(of: "alphafunc") != nil }) {
            self = .holes
        } else if let blend = shader.stages.first?.words(of: "blendfunc"), blend != ["gl_one", "gl_zero"] {
            self = hasAlpha ? .blended(1) : Self.faint
        } else {
            self = .none
        }
    }

    /// Works out how one of the first game's textures lets see through it, which its name says.
    ///
    /// - Parameters:
    ///   - name: The name in lower case.
    ///   - hasAlpha: A Boolean value that indicates whether the picture has holes.
    init(ofName name: String, hasAlpha: Bool) {
        if hasAlpha {
            self = .holes
        } else if name.hasPrefix("*") || Self.isHelper(name) {
            self = Self.faint
        } else {
            self = .none
        }
    }
}

extension ShaderStage {
    /// Returns the words after a keyword.
    ///
    /// - Parameter keyword: The keyword in lower case.
    /// - Returns: The words of its first line in lower case, or `nil` without one.
    fileprivate func words(of keyword: String) -> [String]? {
        let line = lines.first { $0.arguments.first?.lowercasedASCII == keyword }
        return line.map { $0.arguments.dropFirst().map(\.lowercasedASCII) }
    }
}

extension GameProfile {
    /// Returns how opaque a face's surface flags make it.
    ///
    /// - Parameter flags: The flags.
    /// - Returns: The opacity from 0 to 1.
    public func opacity(ofSurfaceFlags flags: UInt32) -> Float {
        surfaceFlags.reduce(1) { $1.bits & flags == 0 ? $0 : min($0, $1.opacity) }
    }
}
