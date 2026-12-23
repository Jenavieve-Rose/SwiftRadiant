// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `tiki.cpp` `Parser::animations`, `Parser::animBlocks`
import RadiantFoundation

extension TikiParser {
    /// Reads the lines of an `animations` block.
    mutating func readAnimations() throws(MalformedDataError) {
        while true {
            guard let word = cursor.next() else { return closedByEnd("animations") }
            if word.isBrace("}") { return }
            guard cursor.onSameLine, let fileWord = cursor.next() else {
                throw failure("animation '\(word.text)' has no file")
            }
            var animation = TikiAnimationDefinition(
                alias: word.text, file: TikiScript.join(definition.path, fileWord.text))
            guard animation.alias.unicodeScalars.count < TikiScript.maximumAliasLength,
                animation.file.unicodeScalars.count < TikiScript.maximumFileLength
            else {
                throw failure("animation name or file exceeds its field: \(animation.alias)")
            }
            try readFlags(cursor.restOfLine(), word: word, into: &animation)
            if cursor.isOpen {
                _ = cursor.next()
                try readAnimationBlocks(into: &animation)
            }
            guard definition.animations.count < TikiScript.maximumAnimations else {
                throw failure("more than \(TikiScript.maximumAnimations) animations")
            }
            definition.animations.append(animation)
        }
    }

    /// Reads the flags after an animation's file.
    private mutating func readFlags(
        _ flags: [String], word: TikiToken, into animation: inout TikiAnimationDefinition
    ) throws(MalformedDataError) {
        var position = 0
        while position < flags.count {
            let flag = flags[position]
            let value = position + 1 < flags.count ? flags[position + 1] : nil
            switch (flag.lowercasedASCII, value) {
            case ("default_angles", _): animation.flags.insert(.defaultAngles)
            case ("deltadriven", _): animation.flags.insert(.deltaDriven)
            case ("notimecheck", _): animation.flags.insert(.noTimeCheck)
            case ("dontrepeate", _): animation.flags.insert(.dontRepeat)
            case ("random", _): animation.flags.insert(.random)
            case ("crossblend", let text?):
                position += 1
                guard let time = Self.integer(text), time >= 0 else { throw failure("bad crossblend '\(text)'") }
                animation.crossBlend = time
            case ("weight", let text?):
                position += 1
                animation.weight = try number(text)
            default:
                unknown(word, "unknown animation flag '\(flag)'")
            }
            position += 1
        }
    }

    /// Reads the `server` and `client` blocks of an animation.
    private mutating func readAnimationBlocks(
        into animation: inout TikiAnimationDefinition
    ) throws(MalformedDataError) {
        while true {
            guard let word = cursor.next() else { return closedByEnd("animation block") }
            if word.isBrace("}") { return }
            switch word.text.lowercasedASCII {
            case "server":
                try open()
                animation.server = try readCommands(into: animation.server, withFrames: true)
            case "client":
                try open()
                animation.client = try readCommands(into: animation.client, withFrames: true)
            default:
                // Only server and client belong here; anything else is a structural slip in the data (a { typed
                // for a }).
                warn(word, "'\(word.text)' skipped inside an animation block")
                skipLineOrBlock()
            }
        }
    }
}
