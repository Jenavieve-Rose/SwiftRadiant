// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation
public import Observation
public import RadiantGames
import RadiantMap

/// A map whose changes weren't saved when the app ended.
///
/// ```swift
/// for map in recovery.maps { print(map.name, map.date) }
/// ```
public struct RecoveredMap: Identifiable, Equatable, Sendable {
    /// What tells the copy from others, also of the same map.
    public let id: UUID

    /// The game the map is for.
    public let game: GameID

    /// The map's own file, or `nil` for one that was never saved.
    public let file: URL?

    /// When the copy was made.
    public let date: Date

    /// The state that the map's own file had when it was last read or saved.
    let stamp: FileStamp?

    /// The map's name.
    public var name: String { file?.deletingPathExtension().lastPathComponent ?? "Untitled" }
}

/// The app's own folder with copies of maps that have unsaved changes.
///
/// A map's own file is never touched. Each copy is a file with the map, and one that says what it is of.
///
/// ```swift
/// let recovery = RecoveryFolder(at: folder)
/// let session = try await recovery.open(recovery.maps[0])
/// ```
@MainActor
@Observable
public final class RecoveryFolder {
    /// What is kept beside a copy.
    struct Label: Codable, Sendable {
        /// The game's identifier.
        let game: String

        /// The path of the map's own file.
        let path: String?

        /// The state of the map's own file.
        let stamp: FileStamp?
    }

    /// The copies that were there when the app started, the newest first.
    ///
    /// Those of the maps that are open now aren't among them.
    public private(set) var maps: [RecoveredMap]

    /// The folder.
    let folder: URL

    /// Looks for copies.
    ///
    /// - Parameter folder: The folder, which is made with the first copy.
    public init(at folder: URL) {
        self.folder = folder
        maps = Self.maps(in: folder)
    }

    /// Opens a copy, which has unsaved changes then.
    ///
    /// The copy stays until the map is saved or closed, and is only no longer offered. Whoever offers it calls
    /// ``take(_:)`` first, as reading takes a while, and ``putBack(_:)`` when it fails.
    ///
    /// - Parameter map: The copy.
    /// - Returns: The map, which belongs to its own file.
    /// - Throws: ``MapFileError`` when the copy can't be read.
    public func open(_ map: RecoveredMap) async throws(MapFileError) -> EditorSession {
        let session = try await EditorSession.recover(map, from: Self.mapFile(of: map.id, in: folder))
        maps.removeAll { $0.id == map.id }
        return session
    }

    /// Takes a copy off the list, as it is about to be opened.
    ///
    /// - Parameter map: The copy.
    /// - Returns: `true` if it was on the list; otherwise, `false`, as somebody else opens it.
    public func take(_ map: RecoveredMap) -> Bool {
        guard let index = maps.firstIndex(where: { $0.id == map.id }) else { return false }
        maps.remove(at: index)
        return true
    }

    /// Offers a copy again, as it couldn't be opened.
    ///
    /// - Parameter map: The copy.
    public func putBack(_ map: RecoveredMap) {
        guard !maps.contains(where: { $0.id == map.id }) else { return }
        maps.append(map)
        maps.sort { $0.date > $1.date }
    }

    /// Deletes a copy.
    ///
    /// - Parameter map: The copy.
    public func delete(_ map: RecoveredMap) {
        Self.delete(map.id, in: folder)
        maps.removeAll { $0.id == map.id }
    }

    /// Finds the copies in a folder.
    ///
    /// - Parameter folder: The folder.
    /// - Returns: The copies, the newest first. A file without its other half is left out.
    private static func maps(in folder: URL) -> [RecoveredMap] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.compactMap { name -> RecoveredMap? in
            guard name.hasSuffix(".json"), let id = UUID(uuidString: String(name.dropLast(5))),
                let data = try? Data(contentsOf: labelFile(of: id, in: folder)),
                let label = try? JSONDecoder().decode(Label.self, from: data), let game = GameID(rawValue: label.game),
                let date = FileStamp.of(mapFile(of: id, in: folder).path(percentEncoded: false))?.date
            else { return nil }
            let file = label.path.map { URL(filePath: $0, directoryHint: .notDirectory) }
            return RecoveredMap(id: id, game: game, file: file, date: date, stamp: label.stamp)
        }
        .sorted { $0.date > $1.date }
    }

    /// Writes a copy.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - label: What it is of.
    ///   - id: The copy.
    ///   - folder: The folder.
    /// - Throws: The system's error.
    @concurrent
    nonisolated static func write(
        _ document: MapDocument, label: Label, of id: UUID, in folder: URL
    ) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(label).write(to: labelFile(of: id, in: folder), options: .atomic)
        try Data(document.bytes).write(to: mapFile(of: id, in: folder), options: .atomic)
    }

    /// Deletes a copy if it is there.
    ///
    /// - Parameters:
    ///   - id: The copy.
    ///   - folder: The folder.
    static func delete(_ id: UUID, in folder: URL) {
        for file in [mapFile(of: id, in: folder), labelFile(of: id, in: folder)] {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Returns the file with a copy's map.
    ///
    /// - Parameters:
    ///   - id: The copy.
    ///   - folder: The folder.
    /// - Returns: The file.
    nonisolated static func mapFile(of id: UUID, in folder: URL) -> URL {
        folder.appending(path: "\(id.uuidString).map", directoryHint: .notDirectory)
    }

    /// Returns the file that says what a copy is of.
    ///
    /// - Parameters:
    ///   - id: The copy.
    ///   - folder: The folder.
    /// - Returns: The file.
    private nonisolated static func labelFile(of id: UUID, in folder: URL) -> URL {
        folder.appending(path: "\(id.uuidString).json", directoryHint: .notDirectory)
    }
}
