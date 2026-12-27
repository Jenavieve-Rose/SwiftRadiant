// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseShaderFile, LoadShaderInfo and LoadShaderImage, id's q3map/shaders.c (reading scripts and
// images through the game's file system instead of the tools' `scripts` folder)

import Foundation
public import RadiantFileSystem
public import RadiantFoundation
import RadiantImages
import RadiantShaders

/// The game's shaders for a compile, read from a `fakk` folder: its PK3 archives and loose files.
///
/// Every `.shader` script in the folder's archives and its `scripts` folder is read, in name order, through the
/// game's file system, so a loose file or a later archive wins as it does in the engine. Images come from the
/// same place, an FTX before a Targa before a JPEG, and so do the static models a map bakes in. Without archives
/// the folder is read as loose files only, as the tools' own `fakk` folder is.
///
/// ```swift
/// let game = try GameShaders(folder: fakkFolder)
/// let result = try await MapCompiler.compile(document: document, shaders: game.shaders)
/// ```
public struct GameShaders: Sendable {
    /// The shaders, for ``MapCompiler/compile(document:shaders:options:file:)``.
    public let shaders: GeometryShaders

    /// The number of shader scripts read.
    public let scriptCount: Int

    /// The number of shaders the scripts define.
    public let shaderCount: Int

    /// Reads the shaders.
    ///
    /// - Parameter folder: The `fakk` folder.
    /// - Throws: ``MalformedDataError`` when the folder has no scripts, or a script or archive is malformed.
    public init(folder: URL) throws(MalformedDataError) {
        let folder = folder.resolvingSymlinksInPath()
        let archives = Self.archives(in: folder)
        let source = archives.isEmpty ? Self.looseSource(folder) : try Self.archiveSource(folder, archives)
        try self.init(
            scripts: source.archiveScripts.union(Self.looseScripts(in: folder)), in: folder.path(percentEncoded: false),
            reader: source.reader)
    }

    /// Reads the shaders of a game whose files are open, with those of its mod.
    ///
    /// - Parameter files: The files.
    /// - Throws: ``MalformedDataError`` when there are no scripts, or a script or archive is malformed.
    public init(files: GameFiles) throws(MalformedDataError) {
        try self.init(
            scripts: Set(files.records(under: "scripts/", endingIn: [".shader"]).map(\.path)), in: "the game",
            reader: { path in (try? files.contents(of: path)) ?? nil })
    }

    /// Reads shader scripts.
    ///
    /// - Parameters:
    ///   - names: The scripts' paths in the game.
    ///   - place: Where they are, for errors.
    ///   - reader: Reads a game file.
    /// - Throws: ``MalformedDataError`` when there are no scripts, or one is malformed.
    private init(
        scripts names: Set<String>, in place: String, reader: @escaping @Sendable (String) -> [UInt8]?
    ) throws(MalformedDataError) {
        guard !names.isEmpty else {
            throw MalformedDataError(
                file: place, section: "scripts", offset: 0, reason: "no shader scripts found")
        }
        let ordered = names.sorted { $0.gameBytes.lexicographicallyPrecedes($1.gameBytes) }
        let library = try ShaderLibrary(scripts: ordered, rule: .first, reader: reader)
        let surfaceList = reader("scripts/surfacelist.txt").map { String(gameBytes: $0) }
        shaders = GeometryShaders(
            library: library, surfaceList: surfaceList, image: { Self.image($0, reader: reader) }, files: reader)
        scriptCount = ordered.count
        shaderCount = library.byName.count
    }

    /// Where a folder's game files are read from.
    private struct FileSource {
        /// Reads a game file, or returns `nil` when there is none.
        let reader: @Sendable (String) -> [UInt8]?

        /// The shader scripts the archives hold, as game paths.
        var archiveScripts: Set<String> = []
    }

    /// Reads a folder without archives as loose files.
    ///
    /// - Parameter folder: The `fakk` folder.
    /// - Returns: The source.
    private static func looseSource(_ folder: URL) -> FileSource {
        FileSource(reader: { path in (try? Data(contentsOf: folder.appending(path: path))).map { [UInt8]($0) } })
    }

    /// Reads a folder's archives and loose files in the order the game searches them.
    ///
    /// - Parameters:
    ///   - folder: The `fakk` folder.
    ///   - archives: Its `.pk3` archives.
    /// - Returns: The source.
    /// - Throws: ``MalformedDataError`` when an archive is malformed.
    private static func archiveSource(_ folder: URL, _ archives: [URL]) throws(MalformedDataError) -> FileSource {
        let files = try GameFiles(folders: GameFolders(gameFolder: folder))
        var names: Set<String> = []
        for archive in archives {
            let zip = try ZipArchive(at: archive, name: archive.lastPathComponent)
            let scripts = zip.entries.map(\.name.lowercasedASCII)
            names.formUnion(scripts.filter { $0.hasPrefix("scripts/") && $0.hasSuffix(".shader") })
        }
        return FileSource(reader: { path in (try? files.contents(of: path)) ?? nil }, archiveScripts: names)
    }

    /// The `.pk3` archives of a folder.
    ///
    /// - Parameter folder: The `fakk` folder.
    /// - Returns: Their locations.
    private static func archives(in folder: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.filter { $0.lowercased().hasSuffix(".pk3") }.sorted().map { folder.appending(path: $0) }
    }

    /// The loose shader scripts of a folder, as game paths.
    ///
    /// - Parameter folder: The `fakk` folder.
    /// - Returns: `scripts/<name>.shader` for each file.
    private static func looseScripts(in folder: URL) -> [String] {
        let scripts = folder.appending(path: "scripts")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: scripts.path(percentEncoded: false))) ?? []
        return names.filter { $0.lowercased().hasSuffix(".shader") }.map { "scripts/\($0.lowercasedASCII)" }
    }

    /// Reads the image for a path without extension: its FTX, else its Targa, else its JPEG (`LoadShaderImage`,
    /// with Ritual's FTX first).
    ///
    /// The game ships most textures only as FTX. Without it a face takes a 64-unit texture and wrong coordinates.
    ///
    /// - Parameters:
    ///   - path: The path, such as `textures/swamps/fl_swamp6`.
    ///   - reader: Reads a game file.
    /// - Returns: The image's size and average colour, or `nil` when there is none.
    private static func image(_ path: String, reader: (String) -> [UInt8]?) -> GeometryImage? {
        if let bytes = reader(path + ".ftx"), let image = try? FTXImage(contents: bytes, file: path) {
            return GeometryImage(image: image.image)
        }
        if let bytes = reader(path + ".tga"), let image = try? TargaImage(contents: bytes, file: path) {
            return GeometryImage(image: image.image)
        }
        if let bytes = reader(path + ".jpg"), let image = try? JPEGImage(contents: bytes, file: path) {
            return GeometryImage(image: image.image)
        }
        return nil
    }
}
