// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation
public import Testing

/// Finds Ritual's 32 compiled example maps (`fakk/maps/example` of the HMF2 Radiant tools), for the collision
/// tests whose oracle digests were made from them (T4.1).
///
/// The folder is `SWIFTRADIANT_EXAMPLES` when set, else an `Example Maps` folder in or above the project. It must
/// hold `letterbox.bsp`. The maps are Ritual's and are never committed.
public enum ExampleMaps {
    /// The environment variable that names the folder.
    public static let environmentKey = "SWIFTRADIANT_EXAMPLES"

    /// The name of the folder looked for in and above the project.
    public static let besideProjectPath = "Example Maps"

    /// The map whose presence marks the folder.
    public static let markerName = "letterbox.bsp"

    /// The folder holding the example maps, or `nil` when there is none.
    public static let directory: URL? = locateDirectory(
        environment: ProcessInfo.processInfo.environment,
        searchingUpwardFrom: URL(filePath: #filePath).deletingLastPathComponent()
    )

    /// A trait that skips a test when the example maps are absent.
    public static var enabled: ConditionTrait {
        .enabled(if: directory != nil, "No example maps (set \(environmentKey) or add \(besideProjectPath))")
    }

    /// The names of the example maps without `.bsp`, sorted by their bytes, as the reference lists them.
    public static var names: [String] {
        guard let directory else { return [] }
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
        return files.filter { $0.hasSuffix(".bsp") }.map { String($0.dropLast(4)) }
            .sorted { Array($0.utf8).lexicographicallyPrecedes(Array($1.utf8)) }
    }

    /// Returns the folder holding the example maps.
    ///
    /// - Parameters:
    ///   - environment: The environment variables, of which only ``environmentKey`` is read.
    ///   - start: The folder where the upward search begins.
    /// - Returns: The folder, or `nil` when the override is bad or no folder holds ``markerName``.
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

    /// Returns `true` if a folder holds ``markerName``; otherwise, `false`.
    ///
    /// - Parameter directory: The folder to look in.
    /// - Returns: `true` if the marker map exists there; otherwise, `false`.
    private static func holdsMaps(_ directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appending(path: markerName).path(percentEncoded: false))
    }
}
