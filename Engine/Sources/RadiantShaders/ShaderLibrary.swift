// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadShaderLibrary`, `ShaderLibrary::find` and `ShaderResolves` in the reference's
// `engine/formats/src/shader.cpp`
public import RadiantFoundation

/// The shaders of every script, by lower-case name.
///
/// The first script that defines a name wins. Which definition counts when that script has several depends on the
/// ``Rule``. All but the first are listed in ``duplicates``.
///
/// ```swift
/// let library = try ShaderLibrary(scripts: paths, rule: .first) { files.contents(of: $0) }
/// let shader = library.find("textures/eden/wall")
/// ```
public struct ShaderLibrary: Equatable, Sendable {
    /// Which of a script's definitions of the same shader counts.
    ///
    /// F.A.K.K.²'s renderer and its map compiler differ. Five of its maps show both for `textures/eden/wl_arch1`: they
    /// were compiled with the first definition's surface flags, and the game draws the last one.
    public enum Rule: Sendable, CaseIterable {
        /// The first, as `FindShaderInShaderText` in Quake III's renderer and `ShaderInfoForShader` in the map
        /// compilers search from the start.
        case first

        /// The last, as `ScanAndLoadShaderFiles` in F.A.K.K.²'s renderer puts each in front of those it read before.
        case last
    }

    /// The shaders, by their names in lower case with `/` for `\`.
    public private(set) var byName: [String: ShaderDefinition] = [:]

    /// The names defined again by a later script, or again in the same one.
    public private(set) var duplicates: [ShaderProblem] = []

    /// The keywords and values the renderer would not recognise, in every script.
    public private(set) var unknown: [ShaderProblem] = []

    /// Reads and parses scripts, in the order given.
    ///
    /// The scripts are read one after another on the caller, as the reader needn't be safe to call from other
    /// threads. Each script parses on its own, so with `isParallel` set they parse at once; the files are
    /// then merged in the order given either way, so the library is the same, and an error is the first the
    /// serial loop would meet: a script that can't be read or doesn't parse, whichever comes first in order.
    ///
    /// - Parameters:
    ///   - scripts: The scripts' game paths, in the order their shaders take precedence.
    ///   - rule: Which definition counts when a script has several of the same shader.
    ///   - isParallel: Whether to parse the scripts at once (`com_parallel 1`) or one after another.
    ///   - reader: Returns a script's bytes, or `nil` when it can't be read.
    /// - Throws: ``MalformedDataError`` when a script can't be read or has a syntax error.
    public init(
        scripts: [String], rule: Rule, isParallel: Bool = true, reader: (String) -> [UInt8]?
    ) throws(MalformedDataError) {
        let contents = scripts.map { script in (script, reader(script)) }
        let files = ParallelStage.mapNow(contents, isParallel: isParallel) { script, bytes in
            Result { () throws(MalformedDataError) -> ShaderFile in
                guard let bytes else {
                    throw MalformedDataError(file: script, offset: 0, reason: "cannot read the shader script")
                }
                return try ShaderFile(contents: bytes, file: script)
            }
        }
        for file in files { add(try file.get(), rule: rule) }
    }

    /// Creates a library from scripts that are parsed already.
    ///
    /// The editor uses it to leave out a script it can't parse and still show the others.
    ///
    /// - Parameters:
    ///   - files: The scripts, in the order they are searched.
    ///   - rule: Which definition counts when a script has several of the same shader.
    public init(files: [ShaderFile], rule: Rule) {
        for file in files { add(file, rule: rule) }
    }

    /// Adds a parsed script's shaders after those already added.
    ///
    /// - Parameters:
    ///   - file: The script.
    ///   - rule: Which definition counts when the script has several of the same shader.
    private mutating func add(_ file: ShaderFile, rule: Rule) {
        unknown += file.unknown
        var ownKeys: Set<String> = []
        for definition in file.shaders {
            let key = Self.key(for: definition.name)
            if let first = byName[key] {
                duplicates.append(
                    ShaderProblem(
                        file: definition.file, line: definition.line,
                        message: "\(definition.name) already defined in \(first.file)"))
                if rule == .last, ownKeys.contains(key) { byName[key] = definition }
            } else {
                byName[key] = definition
                ownKeys.insert(key)
            }
        }
    }

    /// Returns the key a name is stored under: lower case, with `/` for `\`.
    ///
    /// - Parameter name: The shader's name.
    /// - Returns: The key.
    private static func key(for name: String) -> String {
        String(gameBytes: name.gameBytes.map { $0 == UInt8(ascii: "\\") ? UInt8(ascii: "/") : $0.lowercasedASCII })
    }

    /// Returns the shader of a name.
    ///
    /// - Parameter name: The name, in any case, with `/` or `\`.
    /// - Returns: The shader, or `nil` when no script defines it.
    public func find(_ name: String) -> ShaderDefinition? {
        byName[Self.key(for: name)]
    }

    /// Returns `true` if a shader name used by a map or model resolves; otherwise, `false`.
    ///
    /// A name resolves when a script defines it or an image of that name exists (`ShaderResolves`).
    ///
    /// - Parameters:
    ///   - name: The shader's name.
    ///   - exists: Answers whether a game path is in the data.
    /// - Returns: `true` if the name resolves.
    public func resolves(_ name: String, exists: (String) -> Bool) -> Bool {
        find(name) != nil || TextureReference.resolve(name, exists: exists) != nil
    }
}
