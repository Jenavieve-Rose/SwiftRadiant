// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantMap

/// Why a map couldn't be opened or saved.
public enum MapFileError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The file can't be read: its name, and the system's reason.
    case unreadable(String, reason: String)

    /// The file can't be written: its name, and the system's reason.
    case unwritable(String, reason: String)

    /// The map is new and has no file yet.
    case noFile

    /// Another program changed the file since it was read or saved here.
    case changedOnDisk

    /// What is wrong, in a sentence.
    public var description: String {
        switch self {
        case .unreadable(let name, let reason): "\(name) can't be read: \(reason)."
        case .unwritable(let name, let reason): "\(name) can't be saved: \(reason)."
        case .noFile: "The map has no file yet."
        case .changedOnDisk: "Another program changed the map's file."
        }
    }
}

/// What tells one state of a file from another without reading it.
struct FileStamp: Codable, Equatable, Sendable {
    /// When the file was last changed.
    let date: Date?

    /// The file's size in bytes.
    let size: Int?

    /// Looks at a file.
    ///
    /// - Parameter path: The file's path.
    /// - Returns: The file's state, or `nil` when there is no file.
    static func of(_ path: String) -> FileStamp? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        return FileStamp(date: attributes[.modificationDate] as? Date, size: attributes[.size] as? Int)
    }
}

/// Reads and writes map files away from the main actor.
enum MapFile {
    /// Reads a map.
    ///
    /// - Parameters:
    ///   - url: The file.
    ///   - dialect: What the map's game accepts.
    /// - Returns: The map, and the file's state before it was read.
    /// - Throws: ``MapFileError/unreadable(_:reason:)``.
    @concurrent
    static func read(
        _ url: URL, dialect: MapDialect
    ) async throws(MapFileError) -> (document: MapDocument, stamp: FileStamp?) {
        let name = url.lastPathComponent
        let stamp = FileStamp.of(path(of: url))
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw .unreadable(name, reason: reason(for: error))
        }
        do {
            return (try MapDocument(bytes: Array(data), file: name, dialect: dialect), stamp)
        } catch {
            throw .unreadable(name, reason: "\(error.section), \(error.reason)")
        }
    }

    /// Writes a map, replacing the file in one step.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - url: The file. A link is followed.
    ///   - stamp: The state the file has to be in, or `nil` for any.
    /// - Returns: The file's new state.
    /// - Throws: ``MapFileError/changedOnDisk`` or ``MapFileError/unwritable(_:reason:)``.
    @concurrent
    static func write(
        _ document: MapDocument, to url: URL, expecting stamp: FileStamp?
    ) async throws(MapFileError) -> FileStamp? {
        let data = Data(document.bytes)
        let path = path(of: url)
        if let stamp, let present = FileStamp.of(path), present != stamp { throw .changedOnDisk }
        do {
            try data.write(to: URL(filePath: path), options: .atomic)
        } catch {
            throw .unwritable(url.lastPathComponent, reason: reason(for: error))
        }
        return FileStamp.of(path)
    }

    /// Returns the path of the file that a location leads to.
    ///
    /// - Parameter url: The location, which can be a link.
    /// - Returns: The path.
    private static func path(of url: URL) -> String { url.resolvingSymlinksInPath().path(percentEncoded: false) }

    /// Returns the system's reason for an error, without the full stop at its end.
    ///
    /// - Parameter error: The error.
    /// - Returns: The reason.
    private static func reason(for error: any Error) -> String {
        let text = error.localizedDescription
        return text.hasSuffix(".") ? String(text.dropLast()) : text
    }
}
