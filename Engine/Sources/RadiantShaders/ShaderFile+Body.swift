// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `Parser::body`, `Parser::stageBody` and `Parser::checkValues` in the reference's
// `engine/formats/src/shader.cpp`
import RadiantFoundation

extension ShaderParser {
    /// Reads the lines and stages of a shader, after its opening brace.
    ///
    /// An `if` left open ends with the shader.
    ///
    /// - Parameter definition: The shader, which gets what is read.
    /// - Throws: ``MalformedDataError`` for a syntax error.
    mutating func readBody(of definition: inout ShaderDefinition) throws(MalformedDataError) {
        let depth = conditions.count
        while true {
            guard let token = cursor.next() else {
                throw failure(definition.line, "shader \(definition.name) is not closed")
            }
            if token.isBrace("}") {
                restoreConditions(to: depth)
                return
            }
            if token.isBrace("{") {
                guard definition.stages.count < ShaderVocabulary.maximumStages else {
                    throw failure(
                        token.line, "\(definition.name) has more than \(ShaderVocabulary.maximumStages) stages")
                }
                var stage = ShaderStage(condition: currentCondition, line: token.line)
                try readStage(&stage, of: definition.name)
                definition.stages.append(stage)
            } else if try !readConditional(token, in: definition.name) {
                readGeneralLine(token, into: &definition)
            }
        }
    }

    /// Reads one line outside a stage.
    ///
    /// - Parameters:
    ///   - keyword: The keyword token.
    ///   - definition: The shader, which gets the line.
    private mutating func readGeneralLine(_ keyword: ShaderToken, into definition: inout ShaderDefinition) {
        let lowered = keyword.text.lowercasedASCII
        let line = readLine(keyword)
        if lowered.hasPrefix("q3map") || lowered.hasPrefix("qer") {
            if lowered == "qer_editorimage", line.arguments.count > 1 { definition.editorImage = line.arguments[1] }
            if lowered == "qer_nocarve" { definition.forbidsCarving = true }
            if lowered == "qer_trans", line.arguments.count > 1 {
                definition.editorOpacity = min(1, max(0, Self.leadingNumber(of: line.arguments[1])))
            }
            return
        }
        if ShaderVocabulary.general.contains(lowered) {
            check(line, in: definition.name)
            if lowered == "surfaceparm", line.arguments.count > 1 {
                definition.surfaceParameters.append(line.arguments[1].lowercasedASCII)
            }
        } else {
            report(keyword.line, definition.name, "unknown general keyword '\(keyword.text)'")
        }
        definition.general.append(line)
    }

    /// Reads the lines of a stage, after its opening brace.
    ///
    /// - Parameters:
    ///   - stage: The stage, which gets what is read.
    ///   - shader: The shader's name.
    /// - Throws: ``MalformedDataError`` for a syntax error.
    private mutating func readStage(_ stage: inout ShaderStage, of shader: String) throws(MalformedDataError) {
        let depth = conditions.count
        while true {
            guard let token = cursor.next() else { throw failure(stage.line, "stage in \(shader) is not closed") }
            if token.isBrace("}") {
                restoreConditions(to: depth)
                return
            }
            if token.isBrace("{") { throw failure(token.line, "stage nested in a stage in \(shader)") }
            if try readConditional(token, in: shader) { continue }
            let lowered = token.text.lowercasedASCII
            let line = readLine(token)
            if ShaderVocabulary.stage.contains(lowered) {
                check(line, in: shader)
            } else {
                report(token.line, shader, "unknown stage keyword '\(token.text)'")
            }
            try collectTextures(of: line, keyword: lowered, into: &stage, shader: shader)
            stage.lines.append(line)
        }
    }

    /// Takes the images and frame rate of a `map`, `clampmap` or `animmap` line.
    ///
    /// - Parameters:
    ///   - line: The line.
    ///   - keyword: Its keyword, in lower case.
    ///   - stage: The stage, which gets the images.
    ///   - shader: The shader's name.
    /// - Throws: ``MalformedDataError`` for an `animmap` with too many frames.
    private func collectTextures(
        of line: ShaderLine, keyword: String, into stage: inout ShaderStage, shader: String
    ) throws(MalformedDataError) {
        let words = line.arguments
        if keyword == "map" || keyword == "clampmap", words.count > 1 {
            stage.textures.append(words[1])
            stage.clamp = keyword == "clampmap"
        } else if keyword == "animmap", words.count > 2 {
            stage.animationFrequency = Float(words[1]) ?? Self.leadingNumber(of: words[1])
            guard words.count - 2 <= ShaderVocabulary.maximumAnimationFrames else {
                throw failure(
                    line.line, "animMap with more than \(ShaderVocabulary.maximumAnimationFrames) frames")
            }
            stage.textures += words[2...]
        }
    }

    /// Reads the number a word starts with, as `strtof` does.
    ///
    /// - Parameter word: The word.
    /// - Returns: The number, or zero when the word doesn't start with one.
    private static func leadingNumber(of word: String) -> Float {
        var end = word.endIndex
        while end > word.startIndex {
            if let number = Float(word[word.startIndex..<end]) { return number }
            end = word.index(before: end)
        }
        return 0
    }

    /// Checks the enumerated values of a keyword line (`checkValues`).
    ///
    /// - Parameters:
    ///   - line: The line, whose keyword is known.
    ///   - shader: The shader's name.
    private mutating func check(_ line: ShaderLine, in shader: String) {
        let words = line.arguments
        let keyword = words[0].lowercasedASCII
        let first = words.count > 1 ? words[1].lowercasedASCII : ""
        if keyword == "blendfunc" {
            let second = words.count > 2 ? words[2].lowercasedASCII : ""
            let valid =
                ShaderVocabulary.blendShortcuts.contains(first)
                || (ShaderVocabulary.blendFactors.contains(first) && ShaderVocabulary.blendFactors.contains(second))
            if !valid { report(line.line, shader, "unknown blend mode '\(first) \(second)'") }
            return
        }
        if let allowed = ShaderVocabulary.values[keyword], !(keyword == "cull" && first.isEmpty),
            !allowed.contains(first)
        {
            report(line.line, shader, "unknown \(keyword) value '\(first)'")
        }
        if let index = ShaderVocabulary.waveformIndex(of: keyword, in: words),
            !ShaderVocabulary.waveforms.contains(words[index].lowercasedASCII)
        {
            report(line.line, shader, "unknown waveform '\(words[index])'")
        }
    }
}
