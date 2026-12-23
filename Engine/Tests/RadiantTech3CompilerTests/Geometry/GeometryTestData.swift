// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LoadShaderInfo and LoadShaderImage, id's q3map/shaders.c

import Foundation
import RadiantBSP
import RadiantFileSystem
import RadiantImages
import RadiantShaders
import RadiantTestSupport

@testable import RadiantTech3Compiler

/// The shader scripts beside the map sources and the retail data's images, as the geometry tests compile with.
enum GeometryTestData {
    /// The tools' `scripts` folder beside the map sources' `maps` folder.
    static var scriptsDirectory: URL? {
        MapSources.directory?.resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "scripts")
    }

    /// The shaders from the tools' scripts, every `.shader` file in name order, with images and static models
    /// from the retail data when it is there.
    ///
    /// - Returns: The shaders, or `nil` without map sources.
    /// - Throws: An error when a script is malformed or the retail data can't be mounted.
    static func shaders() throws -> GeometryShaders? {
        guard let scripts = scriptsDirectory else { return nil }
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: scripts.path(percentEncoded: false))) ?? [])
            .filter { $0.hasSuffix(".shader") }.sorted()
        let library = try ShaderLibrary(scripts: names, rule: .first) { name in
            (try? Data(contentsOf: scripts.appending(path: name))).map { [UInt8]($0) }
        }
        let surfaceList = try? String(contentsOf: scripts.appending(path: "surfacelist.txt"), encoding: .isoLatin1)
        let images = try RetailImages()
        return GeometryShaders(
            library: library, surfaceList: surfaceList, image: { images?.image($0) },
            files: { try? images?.files.contents(of: $0) })
    }

    /// Shaders from the given script text and no images, for the small built-in maps.
    ///
    /// - Parameter script: The text of one shader script.
    /// - Returns: The shaders.
    /// - Throws: ``MalformedDataError`` when the script is malformed.
    static func plainShaders(script: String = "") throws -> GeometryShaders {
        let library = try ShaderLibrary(scripts: ["test.shader"], rule: .first) { _ in Array(script.utf8) }
        return GeometryShaders(library: library, surfaceList: nil) { _ in nil }
    }
}

/// The retail data's texture images, read through the game's file system.
struct RetailImages: Sendable {
    /// The file system over the retail data.
    let files: GameFiles

    /// Mounts the retail data, or fails when there is none.
    ///
    /// - Throws: An error when the data can't be mounted.
    init?() throws {
        guard let fakk = RetailData.directory?.resolvingSymlinksInPath() else { return nil }
        files = try GameFiles(folders: GameFolders(gameFolder: fakk))
    }

    /// The image for a path without extension: its `.ftx`, else its Targa, else its JPEG.
    ///
    /// The game ships most textures only as `.ftx`, and the renderer looks for that first; without it a face
    /// falls back to a 64-unit texture and its coordinates are scaled wrongly (`homes2evil.bsp`'s
    /// `fl_street1`, 256 square, came out four times too large).
    ///
    /// - Parameter path: The path, such as `textures/swamps/fl_swamp6`.
    /// - Returns: The image's size and average colour, or `nil` when there is none.
    func image(_ path: String) -> GeometryImage? {
        if let bytes = try? files.contents(of: path + ".ftx"), let image = try? FTXImage(contents: bytes, file: path) {
            return GeometryImage(image: image.image)
        }
        if let bytes = try? files.contents(of: path + ".tga"), let image = try? TargaImage(contents: bytes, file: path)
        {
            return GeometryImage(image: image.image)
        }
        if let bytes = try? files.contents(of: path + ".jpg"), let image = try? JPEGImage(contents: bytes, file: path) {
            return GeometryImage(image: image.image)
        }
        return nil
    }
}

extension GeometryTestData {
    /// Our compile as a loaded map, with every cluster visible from every other.
    ///
    /// The BSP stage writes no visibility, and the loader checks each leaf's cluster against the visibility's
    /// cluster count, so the tests stand in an all-visible table the way the engine does for a file without one.
    ///
    /// - Parameters:
    ///   - file: The compiled file.
    ///   - name: The name for errors.
    /// - Returns: The loaded map.
    /// - Throws: ``MalformedDataError`` when the file does not load.
    static func loaded(_ file: BSPFile, name: String) throws -> BSPMap {
        var copy = file
        let clusters = Int(copy.leafs.map(\.cluster).max() ?? -1) + 1
        let rowBytes = (clusters + 7) / 8
        copy.visibility = BSPVisibility(
            clusterCount: clusters, clusterBytes: rowBytes,
            bits: [UInt8](repeating: 0xFF, count: clusters * rowBytes))
        return try BSPMap(bytes: copy.bytes(), name: name)
    }
}
