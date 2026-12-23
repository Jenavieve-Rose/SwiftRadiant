// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation
public import Testing

/// Finds the `.map` sources of Ritual's tools (`fakk/maps` of the HMF2 Radiant tools): 38 maps, among them
/// `swamp1` and `homes2evil`, the map compiler's oracle (Track C).
///
/// The folder is `SWIFTRADIANT_MAP_SOURCES` when set, else a `Map Sources` folder in or above the project. It
/// must hold `homes2evil/homes2evil.map`. The maps are Ritual's and are never committed.
public enum MapSources {
    /// The environment variable that names the folder.
    public static let environmentKey = "SWIFTRADIANT_MAP_SOURCES"

    /// The name of the folder looked for in and above the project.
    public static let besideProjectPath = "Map Sources"

    /// The map whose presence marks the folder, relative to it.
    public static let markerPath = "homes2evil/homes2evil.map"

    /// The folder holding the map sources, or `nil` when there is none.
    public static let directory: URL? = locateDirectory(
        environment: ProcessInfo.processInfo.environment,
        searchingUpwardFrom: URL(filePath: #filePath).deletingLastPathComponent()
    )

    /// A trait that skips a test when the map sources are absent.
    public static var enabled: ConditionTrait {
        .enabled(if: directory != nil, "No map sources (set \(environmentKey) or add \(besideProjectPath))")
    }

    /// The paths, relative to the folder, of every `.map` file under it, sorted by their bytes.
    ///
    /// Backups (`.bak`) and the editor's snapshots are left out; they are not `.map` files.
    public static var mapPaths: [String] {
        guard let directory else { return [] }
        // The folder is usually a link into the tools archive; the enumerator would not go through it.
        let root = directory.resolvingSymlinksInPath().path(percentEncoded: false)
        let paths = FileManager.default.enumerator(atPath: root)?.allObjects.compactMap { $0 as? String } ?? []
        return paths.filter { $0.hasSuffix(".map") }
            .sorted { Array($0.utf8).lexicographicallyPrecedes(Array($1.utf8)) }
    }

    /// The paths, relative to the folder, of the `.bsp` files at its top level, sorted by their bytes.
    ///
    /// These are the retail maps the compiler is checked against (`swamp1.bsp` and `homes2evil.bsp` among them).
    /// A recompile in a subfolder, such as `maps/swamp1/swamp1.bsp`, is not one of them and is left out.
    public static var bspPaths: [String] {
        guard let directory else { return [] }
        let root = directory.resolvingSymlinksInPath().path(percentEncoded: false)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []
        return names.filter { $0.hasSuffix(".bsp") }
            .sorted { Array($0.utf8).lexicographicallyPrecedes(Array($1.utf8)) }
    }

    /// Returns a file's bytes.
    ///
    /// - Parameter path: The file's path relative to the folder.
    /// - Returns: The bytes, or `nil` when the folder or the file is missing.
    public static func bytes(at path: String) -> [UInt8]? {
        guard let directory,
            let data = FileManager.default.contents(
                atPath: directory.appending(path: path).path(percentEncoded: false))
        else { return nil }
        return Array(data)
    }

    /// Returns the folder holding the map sources.
    ///
    /// - Parameters:
    ///   - environment: The environment variables, of which only ``environmentKey`` is read.
    ///   - start: The folder where the upward search begins.
    /// - Returns: The folder, or `nil` when the override is bad or no folder holds ``markerPath``.
    public static func locateDirectory(environment: [String: String], searchingUpwardFrom start: URL) -> URL? {
        if let override = environment[environmentKey] {
            let directory = URL(filePath: override, directoryHint: .isDirectory)
            return holdsMaps(directory) ? directory : nil
        }
        var ancestor = start.standardizedFileURL
        while ancestor.pathComponents.count > 1 {
            let candidate = ancestor.appending(path: besideProjectPath, directoryHint: .isDirectory)
            if holdsMaps(candidate) { return candidate }
            ancestor.deleteLastPathComponent()
        }
        return nil
    }

    /// Returns `true` if a folder holds ``markerPath``; otherwise, `false`.
    ///
    /// - Parameter directory: The folder to look in.
    /// - Returns: `true` if the marker map exists there; otherwise, `false`.
    private static func holdsMaps(_ directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appending(path: markerPath).path(percentEncoded: false))
    }
}
