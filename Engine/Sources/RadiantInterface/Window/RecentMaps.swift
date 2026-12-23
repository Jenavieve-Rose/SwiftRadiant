// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Observation
import RadiantGames
import UniformTypeIdentifiers

/// The maps that were opened last, with a picture of each.
///
/// The list is kept in the settings and the pictures in the user's folder for caches, which macOS may empty.
@MainActor
@Observable
final class RecentMaps {
    /// A map that was open.
    struct Entry: Codable, Equatable, Identifiable {
        /// The path of the map's file.
        let path: String

        /// The game the map is for.
        let game: String

        /// When it was opened or saved last.
        let date: Date

        /// The map's path.
        var id: String { path }

        /// The map's file.
        var url: URL { URL(filePath: path) }

        /// The map's name.
        var name: String { url.deletingPathExtension().lastPathComponent }
    }

    /// The settings key that holds the list.
    private static let key = "RecentMaps"

    /// The most maps that are kept.
    private static let limit = 12

    /// The maps, the last one first.
    ///
    /// One whose file is gone stays, as its disk may only be away.
    private(set) var entries: [Entry]

    /// A number that changes with every new picture.
    private(set) var pictureVersion = 0

    /// Where the list is kept.
    private let defaults: UserDefaults

    /// Where the pictures are kept.
    private let folder: URL

    /// Reads the list.
    ///
    /// - Parameters:
    ///   - defaults: Where the list is kept.
    ///   - folder: Where the pictures are kept.
    init(defaults: UserDefaults, folder: URL) {
        self.defaults = defaults
        self.folder = folder
        entries =
            defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    /// Returns a map's name for the lists, with its folder when another map has the same name.
    ///
    /// - Parameter entry: The map.
    /// - Returns: The name.
    func title(of entry: Entry) -> String {
        guard entries.count(where: { $0.name == entry.name }) > 1 else { return entry.name }
        return "\(entry.name) — \(entry.url.deletingLastPathComponent().lastPathComponent)"
    }

    /// Puts a map at the top of the list.
    ///
    /// - Parameters:
    ///   - url: The map's file.
    ///   - game: The game the map is for.
    ///   - date: The time.
    func add(_ url: URL, game: GameID, date: Date = .now) {
        let path = Self.path(of: url)
        entries.removeAll { $0.path == path }
        entries.insert(Entry(path: path, game: game.rawValue, date: date), at: 0)
        for old in entries.dropFirst(Self.limit) { try? FileManager.default.removeItem(at: pictureFile(of: old.path)) }
        entries = Array(entries.prefix(Self.limit))
        save()
    }

    /// Empties the list and removes its pictures.
    func clear() {
        for entry in entries { try? FileManager.default.removeItem(at: pictureFile(of: entry.path)) }
        entries = []
        save()
    }

    /// Keeps a picture of a map.
    ///
    /// - Parameters:
    ///   - picture: The picture.
    ///   - url: The map's file.
    func setPicture(_ picture: CGImage, for url: URL) async {
        await Self.write(picture, to: pictureFile(of: Self.path(of: url)))
        pictureVersion += 1
    }

    /// Returns the picture of a map.
    ///
    /// - Parameter entry: The map.
    /// - Returns: The picture, or `nil` when there is none.
    func picture(of entry: Entry) async -> CGImage? { await Self.read(pictureFile(of: entry.path)) }

    /// Returns a file's path with links resolved, so that a map is listed once.
    ///
    /// - Parameter url: The file.
    /// - Returns: The path.
    private static func path(of url: URL) -> String { url.resolvingSymlinksInPath().path(percentEncoded: false) }

    /// Returns where a map's picture is kept.
    ///
    /// - Parameter path: The map's path, whose digest makes a name of a fixed length.
    /// - Returns: The file.
    private func pictureFile(of path: String) -> URL {
        let name = SHA256.hash(data: Data(path.utf8)).prefix(16).map { String($0, radix: 16) }.joined(separator: "-")
        return folder.appending(path: "\(name).jpg")
    }

    /// Writes the list to the settings.
    private func save() {
        // The list holds only text and dates, which always encode.
        guard let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// Writes a picture.
    ///
    /// One that can't be written is only missed in the welcome window.
    ///
    /// - Parameters:
    ///   - picture: The picture.
    ///   - file: The file.
    @concurrent
    private static func write(_ picture: CGImage, to file: URL) async {
        let data = NSMutableData()
        let type = UTType.jpeg.identifier as CFString
        guard let destination = CGImageDestinationCreateWithData(data, type, 1, nil) else { return }
        let options = [kCGImageDestinationLossyCompressionQuality: 0.85]
        CGImageDestinationAddImage(destination, picture, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? (data as Data).write(to: file, options: .atomic)
    }

    /// Reads a picture.
    ///
    /// - Parameter file: The file.
    /// - Returns: The picture, or `nil` when the file isn't there or isn't a picture.
    @concurrent
    private static func read(_ file: URL) async -> CGImage? {
        guard let data = try? Data(contentsOf: file),
            let source = CGImageSourceCreateWithData(data as CFData, nil)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}
