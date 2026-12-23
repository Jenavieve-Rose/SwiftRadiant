// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation
public import Testing

/// An installed game whose retail data tests tagged `.retailData` read.
///
/// Each is the folder that holds the game's folders, such as the one with `baseq3` in it. It is looked for first
/// where an environment variable says, then in the folders above the project. ``RetailData`` stays the way to
/// F.A.K.K.²'s own `fakk` folder.
///
/// ```swift
/// @Test("Every pak opens", .tags(.retailData), InstalledGame.quake2.enabled)
/// func opens() throws {
///     let folder = try #require(InstalledGame.quake2.directory)
/// }
/// ```
public enum InstalledGame: String, CaseIterable, Sendable {
    /// Heavy Metal: F.A.K.K.².
    case fakk2

    /// Quake III Arena, with Team Arena when it is installed.
    case quake3

    /// Quake II, with its mission packs when they are installed.
    case quake2

    /// Quake as it was sold in 1996, with its mission packs when they are installed.
    case quake

    /// Quake as it was released again in 2021.
    case quakeRerelease = "quake_rerelease"

    /// The environment variable that names the folder.
    public var environmentKey: String { "SWIFTRADIANT_\(rawValue.uppercased())_FOLDER" }

    /// The folder's path below a folder above the project.
    private var besideProjectPath: String {
        switch self {
        case .fakk2: "Heavy Metal - FAKK 2"
        case .quake3: "Quake3_Mac/Game3"
        case .quake2: "Quake2_Mac/Game2"
        case .quake: "Quake_Mac/Original Files"
        case .quakeRerelease: "Quake_Mac/Game Files"
        }
    }

    /// The folder that holds the game's folders, or `nil` when it isn't installed.
    public var directory: URL? {
        if let path = ProcessInfo.processInfo.environment[environmentKey] {
            let folder = URL(filePath: path, directoryHint: .isDirectory)
            return FileManager.default.fileExists(atPath: path) ? folder : nil
        }
        var ancestor = URL(filePath: #filePath).deletingLastPathComponent().standardizedFileURL
        while ancestor.pathComponents.count > 1 {
            let folder = ancestor.appending(path: besideProjectPath, directoryHint: .isDirectory)
            if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) {
                return folder.resolvingSymlinksInPath()
            }
            ancestor.deleteLastPathComponent()
        }
        return nil
    }

    /// The trait that skips a test when the game isn't installed.
    public var enabled: ConditionTrait {
        .enabled(if: directory != nil, "\(rawValue) isn't installed: set \(environmentKey) to its folder")
    }

    /// The installed games.
    public static let installed = allCases.filter { $0.directory != nil }
}
