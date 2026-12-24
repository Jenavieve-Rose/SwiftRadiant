// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `ShaderLine`, `ShaderStage`, `ShaderDef` and `ShaderProblem` in the reference's
// `engine/formats/include/fakk/shader.h`

/// The condition an `if` block puts on the lines in it.
///
/// A renderer picks the multi-texture or single-texture path with it.
public enum ShaderCondition: Equatable, Sendable {
    /// `if 0`.
    case never

    /// `if 1`.
    case always

    /// `if mtex`: the card draws two textures in one pass.
    case multitexture

    /// `if no_mtex`: it draws one.
    case singleTexture

    /// Any other word, which the parser reports; it is in lower case.
    case unrecognised(String)

    /// Reads the word after `if`.
    ///
    /// - Parameter word: The word, in lower case.
    init(word: String) {
        switch word {
        case "0": self = .never
        case "1": self = .always
        case "mtex": self = .multitexture
        case "no_mtex": self = .singleTexture
        default: self = .unrecognised(word)
        }
    }

    /// Whether the word is one the renderer knows.
    var isRecognised: Bool {
        if case .unrecognised = self { return false }
        return true
    }
}

/// One keyword line of a shader or of one of its stages.
public struct ShaderLine: Equatable, Sendable {
    /// The words, the keyword first, as written.
    public var arguments: [String]

    /// The `if` block the line is in, or `nil` outside one.
    public var condition: ShaderCondition?

    /// The line number in the script, from 1.
    public var line: Int
}

/// One stage of a shader: a `{ … }` block.
public struct ShaderStage: Equatable, Sendable {
    /// The images of `map`, `clampmap` or `animmap`. `$lightmap` and `$whiteimage` are built in.
    public var textures: [String] = []

    /// Whether the image comes from `clampmap`.
    public var clamp = false

    /// The frames a second of `animmap` plays, or zero.
    public var animationFrequency: Float = 0

    /// Every keyword line of the stage, the `map` line included.
    public var lines: [ShaderLine] = []

    /// The `if` block the stage is in, or `nil` outside one.
    public var condition: ShaderCondition?

    /// The line number of the stage's opening brace.
    public var line: Int
}

/// One shader of a script.
public struct ShaderDefinition: Equatable, Sendable {
    /// The shader's name, as written.
    public var name: String

    /// The script's path.
    public var file: String

    /// The line number of the name.
    public var line: Int

    /// The image of `qer_editorimage`, or an empty string.
    public var editorImage = ""

    /// How opaque `qer_trans` makes the surface in an editor, or `nil` without one.
    public var editorOpacity: Float?

    /// Whether `qer_nocarve` asks an editor never to cut brushes with this shader.
    public var forbidsCarving = false

    /// The values of `surfaceparm`, in lower case.
    public var surfaceParameters: [String] = []

    /// Every general keyword line.
    public var general: [ShaderLine] = []

    /// The stages, in order.
    public var stages: [ShaderStage] = []
}

/// A keyword or value the renderer would not recognise, or a name defined twice.
public struct ShaderProblem: Equatable, Sendable {
    /// The script's path.
    public var file: String

    /// The line number in the script.
    public var line: Int

    /// What is wrong, naming the shader.
    public var message: String
}
