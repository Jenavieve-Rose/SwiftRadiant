// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFileSystem

/// Every map source on this computer, loose or inside a game's archives, for tests that read them all.
///
/// The maps are read where they are and never committed.
///
/// ```swift
/// @Test(.tags(.retailData), arguments: MapCorpus.found)
/// func opens(corpus: MapCorpus) throws {
///     for map in try corpus.maps() { … }
/// }
/// ```
public enum MapCorpus: String, CaseIterable, Sendable {
    /// Ritual's sources for F.A.K.K.², and one map inside the game.
    case fakk2

    /// Quake III and its mods.
    case quake3

    /// Quake II.
    case quake2

    /// The first Quake with its mods, and one of id's own sources.
    case quake

    /// Alice's fan maps.
    case alice

    /// Ritual's sources for Elite Force II.
    case eliteForce2

    /// A map source.
    public struct Map: Sendable {
        /// The file's name, with the archive that holds it.
        public let name: String

        /// The file.
        public let bytes: [UInt8]
    }

    /// The corpora whose folders are on this computer.
    public static let found = allCases.filter { !$0.folders.isEmpty }

    /// The folders to search, with every folder and archive in them.
    private var folders: [URL] {
        let folders: [URL?] =
            switch self {
            case .fakk2: [MapSources.directory, InstalledGame.fakk2.directory]
            case .quake3: [InstalledGame.quake3.directory]
            case .quake2: [InstalledGame.quake2.directory]
            case .quake:
                [
                    InstalledGame.quake.directory, InstalledGame.quakeRerelease.directory,
                    Self.above("Quake-Tools-master/QuakeEd"),
                ]
            case .alice: [Self.besideRitualTools("NetRadiant/alice.game")]
            case .eliteForce2: [Self.besideRitualTools("UberRadiant-ef2/base/maps")]
            }
        return folders.compactMap(\.self)
    }

    /// Reads every map of the corpus once, however many copies there are.
    ///
    /// Files that end in `.map` but hold no entity, such as a menu's picture list, are left out.
    ///
    /// - Returns: The maps, in the order of their names.
    /// - Throws: An error for an archive or a file that can't be read.
    public func maps() throws -> [Map] {
        var seen: Set<[UInt8]> = []
        return try folders.flatMap(Self.maps).filter { map in
            map.bytes.firstRange(of: Array("\"classname\"".utf8)) != nil && seen.insert(map.bytes).inserted
        }
    }

    /// Reads the maps in a folder and in the archives there.
    ///
    /// - Parameter folder: The folder.
    /// - Returns: The maps, in the order of their names.
    /// - Throws: An error for an archive or a file that can't be read.
    private static func maps(in folder: URL) throws -> [Map] {
        let root = folder.resolvingSymlinksInPath()
        let paths = FileManager.default.enumerator(atPath: root.path(percentEncoded: false))?.allObjects ?? []
        return try paths.compactMap { $0 as? String }.sorted().flatMap { path in
            let url = root.appending(path: path)
            switch url.pathExtension.lowercased() {
            case "map", "bak": return [Map(name: path, bytes: Array(try Data(contentsOf: url)))]
            case "pk3":
                let archive = try ZipArchive(at: url, name: path)
                return try archive.entries.filter { isMap($0.name) }
                    .map { Map(name: "\(path)/\($0.name)", bytes: try archive.contents(of: $0)) }
            case "pak":
                let archive = try PackArchive(at: url, name: path)
                return try archive.entries.filter { isMap($0.name) }
                    .map { Map(name: "\(path)/\($0.name)", bytes: try archive.contents(of: $0)) }
            default: return []
            }
        }
    }

    /// Returns `true` if a file's name is a map source's; otherwise, `false`.
    ///
    /// - Parameter name: The name.
    /// - Returns: `true` if it ends in `.map`.
    private static func isMap(_ name: String) -> Bool { name.lowercased().hasSuffix(".map") }

    /// Finds a folder in the folders above the project.
    ///
    /// - Parameter path: The folder's path below one of them.
    /// - Returns: The folder, or `nil` when it isn't there.
    private static func above(_ path: String) -> URL? {
        search(path, from: URL(filePath: #filePath).deletingLastPathComponent().standardizedFileURL)
    }

    /// Finds a folder in the archive of Ritual's tools, which holds ``MapSources/directory``.
    ///
    /// - Parameter path: The folder's path in the archive.
    /// - Returns: The folder, or `nil` when it isn't there.
    private static func besideRitualTools(_ path: String) -> URL? {
        MapSources.directory.flatMap { search(path, from: $0.resolvingSymlinksInPath()) }
    }

    /// Finds a folder below a place or any folder that holds it.
    ///
    /// - Parameters:
    ///   - path: The folder's path.
    ///   - start: The place.
    /// - Returns: The folder, or `nil` when it isn't there.
    private static func search(_ path: String, from start: URL) -> URL? {
        var ancestor = start
        while ancestor.pathComponents.count > 1 {
            let folder = ancestor.appending(path: path, directoryHint: .isDirectory)
            if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) { return folder }
            ancestor.deleteLastPathComponent()
        }
        return nil
    }
}
