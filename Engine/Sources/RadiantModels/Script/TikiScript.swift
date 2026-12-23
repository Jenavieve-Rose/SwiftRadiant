// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `tiki.cpp` `ParseTiki`, and `tiki.h` limits
public import RadiantFoundation

/// The parser of Ritual's `.tik` model definitions.
///
/// A `.tik` file names a model's skeleton and meshes, its surfaces' shaders, its `init` commands and its
/// animations with their frame commands, and may `$include` other files and `$define` words. The grammar is the
/// reference's: unknown keywords are collected, not skipped silently, and structure the retail files get wrong
/// is a warning.
///
/// ```swift
/// let definition = try TikiScript.parse(bytes, file: "models/obj_toilet.tik") { path in files[path] }
/// print(definition.animations.count)
/// ```
public enum TikiScript {
    /// The deepest `$include` nesting allowed.
    public static let maximumIncludeDepth = 8

    /// The most animations one model may define (`MAX_TIKI_ALIASES`).
    public static let maximumAnimations = 4095

    /// The most surface lines a model may have, not counting `all` (`TIKI_MAX_SURFACES`).
    public static let maximumSurfaces = 32

    /// The most skins a surface may have (`MAX_TIKI_SKINS`).
    public static let maximumSkins = 4

    /// The most arguments a command may have (`MAX_ARGS_PER_CMD`).
    public static let maximumArguments = 32

    /// The most commands in one block, with the lines of `(` and `)` groups counted.
    public static let maximumCommands = 4096

    /// The longest animation alias, with its end (`MAX_ANIMDEFNAME`).
    public static let maximumAliasLength = 48

    /// The longest animation file name, with its end (`MAX_ANIMFULLNAME`).
    public static let maximumFileLength = 128

    /// Parses a `.tik` file and the files it includes.
    ///
    /// - Parameters:
    ///   - bytes: The `.tik` file's contents.
    ///   - file: Its game path.
    ///   - reader: Returns the contents of an included file by game path, or `nil` when there is none.
    /// - Returns: What the files define, with unknown keywords and tolerated slips listed in it.
    /// - Throws: ``MalformedDataError`` when a file can't be read, has an unclosed quote, includes itself or
    ///   nests includes too deep, or has syntax or a value the parser refuses.
    public static func parse(
        _ bytes: [UInt8], file: String, reader: (String) -> [UInt8]?
    ) throws(MalformedDataError) -> TikiModelDefinition {
        var flattener = TikiFlattener()
        try flattener.add(file, bytes: bytes, reader: reader, depth: 0)
        var definition = TikiModelDefinition(name: file)
        definition.includes = flattener.includes
        var parser = TikiParser(
            cursor: TikiCursor(tokens: flattener.tokens), files: flattener.files, definition: definition)
        try parser.run()
        return parser.definition
    }

    /// Returns a game path as the include check compares it: lower case, with `/` for `\`.
    ///
    /// - Parameter path: A game path.
    /// - Returns: The key.
    static func normalised(_ path: String) -> String {
        String(path.lowercasedASCII.map { $0 == "\\" ? "/" : $0 })
    }

    /// Joins a directory and a file name (`JoinPath`), turning `\` into `/`.
    ///
    /// - Parameters:
    ///   - directory: The directory, which may be empty.
    ///   - file: The file name.
    /// - Returns: The path.
    static func join(_ directory: String, _ file: String) -> String {
        let name = String(file.map { $0 == "\\" ? "/" : $0 })
        guard !directory.isEmpty else { return name }
        var folder = String(directory.map { $0 == "\\" ? "/" : $0 })
        while folder.last == "/" { folder.removeLast() }
        return folder + "/" + name
    }
}
