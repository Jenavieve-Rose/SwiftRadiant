// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation

/// What a game is played with: a Mac app, or a Windows program in one of CrossOver's bottles.
///
/// ```swift
/// guard let program = GameProgram(at: url) else { return }
/// print(program.name)
/// ```
public enum GameProgram: Codable, Hashable, Sendable {
    /// An app, by its path.
    case app(path: String)

    /// A program in a bottle.
    ///
    /// The path is the Mac's, and leads into the bottle's drive.
    case bottled(path: String, bottle: String)

    /// Looks at what the mapper chose.
    ///
    /// - Parameter url: The app or the program. It is `nil` for anything else, and for a program outside a bottle, which
    ///   nothing could start.
    public init?(at url: URL) {
        let url = url.standardizedFileURL
        let path = Self.path(of: url)
        switch url.pathExtension.lowercased() {
        case "app": self = .app(path: path)
        case "exe":
            let parts = url.pathComponents
            guard let bottles = parts.lastIndex(of: "Bottles"), parts.indices.contains(bottles + 2),
                parts[bottles + 2].hasPrefix("drive_") || parts[bottles + 2] == "dosdevices"
            else { return nil }
            self = .bottled(path: path, bottle: parts[bottles + 1])
        default: return nil
        }
    }

    /// Where CrossOver keeps its bottles, or `nil` when it has none on this Mac.
    public static var bottles: URL? {
        let folder = URL.applicationSupportDirectory.appending(
            path: "CrossOver/Bottles", directoryHint: .isDirectory)
        return FileManager.default.fileExists(atPath: path(of: folder)) ? folder : nil
    }

    /// The app or the program.
    public var url: URL {
        switch self {
        case .app(let path): URL(filePath: path, directoryHint: .isDirectory)
        case .bottled(let path, _): URL(filePath: path, directoryHint: .notDirectory)
        }
    }

    /// The name to show, with the bottle's.
    public var name: String {
        switch self {
        case .app: url.deletingPathExtension().lastPathComponent
        case .bottled(_, let bottle): "\(url.lastPathComponent) in “\(bottle)”"
        }
    }

    /// Whether it is still there.
    public var exists: Bool { FileManager.default.fileExists(atPath: Self.path(of: url)) }

    /// The folder of a program in a bottle, in which it finds its game, or `nil` for an app.
    public var gameFolder: URL? {
        if case .bottled = self { url.deletingLastPathComponent() } else { nil }
    }

    /// Returns a location's path, without a slash at its end.
    ///
    /// - Parameter url: The location.
    /// - Returns: The path.
    private static func path(of url: URL) -> String {
        let path = url.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
