// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `ParseShaderFile` and `Parser` in the reference's `engine/formats/src/shader.cpp`
public import RadiantFoundation

/// The shaders of one script, and the lines of it the retail renderer would not recognise.
///
/// The grammar and keywords are those of "Quake 3: Arena Shader Manual with FAKK2 Additions". Lines starting
/// with `q3map` or `qer` belong to the map compiler and the editor and are skipped, except for
/// `qer_editorimage`, which is kept. `if <0|1|mtex|no_mtex>` … `endif` blocks are kept: each stage and line
/// records the condition it is under.
///
/// ```swift
/// let file = try ShaderFile(contents: bytes, file: "scripts/gfx.shader")
/// let names = file.shaders.map(\.name)
/// ```
public struct ShaderFile: Equatable, Sendable {
    /// The shaders, in order.
    public private(set) var shaders: [ShaderDefinition] = []

    /// The keywords and values the renderer would not recognise.
    public private(set) var unknown: [ShaderProblem] = []

    /// Parses a script.
    ///
    /// - Parameters:
    ///   - contents: The whole script.
    ///   - file: The script's path, for the shaders and for error messages.
    /// - Throws: ``MalformedDataError`` for a syntax error: braces that aren't balanced, a stage in a stage,
    ///   an `endif` without an `if`, or a limit passed (eight stages, 64 `animmap` frames, 4096 shaders). An
    ///   unknown keyword is not one: it is listed in ``unknown``.
    public init(contents: [UInt8], file: String) throws(MalformedDataError) {
        var parser = ShaderParser(
            file: file, tokens: try ShaderTokenizer.tokens(of: contents, file: file))
        try parser.run()
        shaders = parser.shaders
        unknown = parser.unknown
    }
}

/// The state of a parse (`Parser`).
struct ShaderParser {
    /// The script's path.
    let file: String

    /// The tokens still to read.
    var cursor: ShaderCursor

    /// The shaders so far.
    var shaders: [ShaderDefinition] = []

    /// The problems so far.
    var unknown: [ShaderProblem] = []

    /// The `if` blocks that are open, innermost last.
    var conditions: [ShaderCondition?] = []

    /// Creates a parser.
    ///
    /// - Parameters:
    ///   - file: The script's path.
    ///   - tokens: The script's tokens.
    init(file: String, tokens: [ShaderToken]) {
        self.file = file
        cursor = ShaderCursor(tokens)
    }

    /// Reads every shader of the script.
    ///
    /// - Throws: ``MalformedDataError`` for a syntax error.
    mutating func run() throws(MalformedDataError) {
        while let name = cursor.next() {
            if !name.isQuoted, name.text == "{" || name.text == "}" {
                throw failure(name.line, "expected a shader name, found \(name.text)")
            }
            guard let opening = cursor.peek, opening.text == "{" else {
                throw failure(name.line, "shader \(name.text) has no body")
            }
            _ = cursor.next()
            var definition = ShaderDefinition(name: name.text, file: file, line: name.line)
            try readBody(of: &definition)
            guard shaders.count < ShaderVocabulary.maximumShadersPerFile else {
                throw failure(name.line, "too many shaders")
            }
            shaders.append(definition)
        }
    }

    /// Makes the error for a syntax problem.
    ///
    /// - Parameters:
    ///   - line: The line number.
    ///   - message: What is wrong.
    /// - Returns: The error.
    func failure(_ line: Int, _ message: String) -> MalformedDataError {
        MalformedDataError(file: file, section: "shader", offset: 0, reason: "line \(line): \(message)")
    }

    /// Records a keyword or value the renderer would not recognise.
    ///
    /// - Parameters:
    ///   - line: The line number.
    ///   - shader: The shader's name.
    ///   - message: What is not recognised.
    mutating func report(_ line: Int, _ shader: String, _ message: String) {
        unknown.append(ShaderProblem(file: file, line: line, message: "\(shader): \(message)"))
    }

    /// The condition of the innermost open `if`, or `nil` outside one or for an `if` without a word.
    var currentCondition: ShaderCondition? { conditions.last ?? nil }

    /// Closes the `if` blocks a body or stage left open, or reopens ones it closed, as `resize` does.
    ///
    /// - Parameter depth: The number of blocks that were open when the body began.
    mutating func restoreConditions(to depth: Int) {
        if conditions.count > depth { conditions.removeSubrange(depth...) }
        while conditions.count < depth { conditions.append(nil) }
    }

    /// Reads a keyword's line, the keyword already taken.
    ///
    /// - Parameter keyword: The keyword token.
    /// - Returns: The line.
    mutating func readLine(_ keyword: ShaderToken) -> ShaderLine {
        ShaderLine(
            arguments: [keyword.text] + cursor.restOfLine(), condition: currentCondition, line: keyword.line)
    }

    /// Handles `if` and `endif`, which may appear at either level.
    ///
    /// - Parameters:
    ///   - token: The token just taken.
    ///   - shader: The shader's name.
    /// - Returns: `true` when the token was one of them and its line has been read.
    /// - Throws: ``MalformedDataError`` for an `endif` without an `if`.
    mutating func readConditional(_ token: ShaderToken, in shader: String) throws(MalformedDataError) -> Bool {
        switch token.text.lowercasedASCII {
        case "if":
            let word = cursor.restOfLine().first?.lowercasedASCII ?? ""
            let condition = word.isEmpty ? nil : ShaderCondition(word: word)
            if condition?.isRecognised != true { report(token.line, shader, "unknown if condition '\(word)'") }
            conditions.append(condition)
            return true
        case "endif":
            guard !conditions.isEmpty else { throw failure(token.line, "endif without if") }
            conditions.removeLast()
            _ = cursor.restOfLine()
            return true
        default:
            return false
        }
    }
}
