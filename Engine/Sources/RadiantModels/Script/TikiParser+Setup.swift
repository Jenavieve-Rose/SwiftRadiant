// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `tiki.cpp` `Parser::setup`, `Parser::surface`
import RadiantFoundation

extension TikiParser {
    /// Reads the lines of a `setup` block.
    mutating func readSetup() throws(MalformedDataError) {
        while true {
            guard let word = cursor.next() else { return closedByEnd("setup") }
            if word.isBrace("}") { return }
            let arguments = cursor.restOfLine()
            try readSetupLine(word, arguments)
            if cursor.isOpen { throw failure("unexpected { in setup") }
        }
    }

    /// Handles one line of `setup`.
    private mutating func readSetupLine(_ word: TikiToken, _ arguments: [String]) throws(MalformedDataError) {
        let keyword = word.text.lowercasedASCII
        func need(_ count: Int) throws(MalformedDataError) {
            guard arguments.count >= count else { throw failure("'\(word.text)' needs \(count) values") }
        }
        switch keyword {
        case "scale", "lod_scale", "lod_bias", "radius":
            try need(1)
            let value = try number(arguments[0])
            switch keyword {
            case "scale": definition.scale = value
            case "lod_scale":
                definition.lodScale = value
                definition.hasLodScale = true
            case "lod_bias": definition.lodBias = value
            default: definition.radius = value
            }
        case "origin", "lightoffset":
            try need(3)
            let vector = Vector3(try number(arguments[0]), try number(arguments[1]), try number(arguments[2]))
            if keyword == "origin" { definition.origin = vector } else { definition.lightOffset = vector }
        case "path":
            try need(1)
            definition.path = arguments[0]
        case "skelmodel":
            try need(1)
            definition.skeletonModel = TikiScript.join(definition.path, arguments[0])
        case "surface":
            try need(1)
            try readSurface(word, arguments)
        default:
            unknown(word, "unknown setup keyword '\(word.text)'")
        }
    }

    /// Returns the index of the surface line of a name, adding it if it is new.
    private mutating func surfaceIndex(named name: String) -> Int {
        if let index = definition.surfaces.firstIndex(where: { $0.name.matchesIgnoringCase(name) }) {
            return index
        }
        definition.surfaces.append(TikiSurfaceDefinition(name: name))
        return definition.surfaces.count - 1
    }

    /// Handles a `surface <name> ...` line.
    ///
    /// - Parameters:
    ///   - word: The `surface` word, where unknown words are reported.
    ///   - arguments: The rest of the line.
    /// - Throws: ``MalformedDataError`` for a bad value or too many surfaces or skins.
    private mutating func readSurface(_ word: TikiToken, _ arguments: [String]) throws(MalformedDataError) {
        let index = surfaceIndex(named: arguments[0])
        if definition.surfaces.count > TikiScript.maximumSurfaces + 1 {  // + "all"
            throw failure("more than \(TikiScript.maximumSurfaces) surfaces")
        }
        var position = 1
        while position < arguments.count {
            let item = arguments[position]
            let value = position + 1 < arguments.count ? arguments[position + 1] : nil
            switch (item.lowercasedASCII, value) {
            case ("shader", let name?):
                try addShader(name, to: index)
                position += 1
            case ("flags", let name?):
                position += 1
                if let flag = Self.surfaceFlag(name) {
                    definition.surfaces[index].setFlags.formUnion(flag)
                } else {
                    unknown(word, "unknown surface flag '\(name)'")
                }
            case ("damage", let amount?):
                definition.surfaces[index].damage = try number(amount)
                position += 1
            case ("+nodraw", _):
                definition.surfaces[index].setFlags.insert(.noDraw)
                definition.surfaces[index].clearFlags.remove(.noDraw)
            case ("-nodraw", _):
                definition.surfaces[index].clearFlags.insert(.noDraw)
                definition.surfaces[index].setFlags.remove(.noDraw)
            default:
                unknown(word, "unknown surface keyword '\(item)'")
            }
            position += 1
        }
    }

    /// Adds a skin to a surface line.
    private mutating func addShader(_ name: String, to index: Int) throws(MalformedDataError) {
        guard definition.surfaces[index].shaders.count < TikiScript.maximumSkins else {
            throw failure(
                "surface \(definition.surfaces[index].name) has more than \(TikiScript.maximumSkins) skins")
        }
        definition.surfaces[index].shaders.append(
            name.contains(".") ? TikiScript.join(definition.path, name) : name)
        definition.surfaces[index].shaderDirectories.append(definition.path)
    }

    /// Returns the flags a `flags` word names, or `nil` when it names none.
    private static func surfaceFlag(_ name: String) -> TikiSurfaceFlags? {
        switch name.lowercasedASCII {
        case "skin1": .skin1
        case "skin2": .skin2
        case "skin3": [.skin1, .skin2]
        case "nodraw": .noDraw
        case "crossfade": .crossfade
        case "nodamage": .noDamage
        case "nomipmaps": .noMipmaps
        case "nopicmip": .noPicmip
        default: nil
        }
    }
}
