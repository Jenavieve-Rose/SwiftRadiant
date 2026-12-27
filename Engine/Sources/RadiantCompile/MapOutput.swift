// SPDX-License-Identifier: GPL-2.0-or-later
import CryptoKit
public import Foundation
public import RadiantFileSystem
public import RadiantGames

/// Why a compiled map couldn't be written.
public struct MapOutputError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The file's name.
    public let name: String

    /// What the system says.
    public let reason: String

    /// What went wrong, in a sentence.
    public var description: String { "\(name) can’t be written: \(reason)" }
}

/// The files the app wrote, by which it knows its own later.
///
/// A file counts as the app's only while its contents are those the app wrote.
public struct WrittenMaps: Codable, Equatable, Sendable {
    /// A file the app wrote.
    public struct File: Equatable, Sendable {
        /// Where it is.
        fileprivate let path: String

        /// What identifies its contents.
        fileprivate let digest: String
    }

    /// What identifies the contents of each file, by its path.
    private var digests: [String: String] = [:]

    /// Creates an empty record.
    public init() {}

    /// Adds a file the app has just written.
    ///
    /// - Parameter file: The file.
    public mutating func add(_ file: File) { digests[file.path] = file.digest }

    /// Returns whether the app wrote a file as it is now.
    ///
    /// - Parameter file: The file.
    /// - Returns: `true` if it did.
    fileprivate func contains(_ file: File) -> Bool { digests[file.path] == file.digest }
}

/// Where the compiled form of a map goes, or a file that belongs to it: the `maps` folder of its game or mod.
///
/// ```swift
/// let output = MapOutput(map: "room", in: installation, addOn: nil)
/// guard output.owner(in: written) != .someoneElse else { return ask() }
/// written.add(try output.write(map.bytes))
/// ```
public struct MapOutput: Equatable, Sendable {
    /// Whose file is in the place.
    public enum Owner: Equatable, Sendable {
        /// The app wrote it, and nobody changed it since.
        case app

        /// The mapper, another program or the game wrote it.
        case someoneElse
    }

    /// The map's name, as the game's console takes it.
    public let map: String

    /// The file.
    public let file: URL

    /// Creates the place of a map.
    ///
    /// - Parameters:
    ///   - map: The map's name, without its folder and extension.
    ///   - installation: The game.
    ///   - addOn: The mission pack or mod it is for, or `nil`.
    ///   - ending: The file's extension, which is that of a compiled map unless the file only belongs to one.
    public init(map: String, in installation: GameInstallation, addOn: AddOn?, ending: String = "bsp") {
        self.map = map
        file = installation.folder(of: addOn).appending(path: "maps", directoryHint: .isDirectory)
            .appending(path: "\(map).\(ending)", directoryHint: .notDirectory)
    }

    /// Returns whose file is in the place now.
    ///
    /// - Parameter written: The files the app wrote.
    /// - Returns: The owner, or `nil` when there is no file.
    public func owner(in written: WrittenMaps) -> Owner? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return current.map(written.contains) ?? false ? .app : .someoneElse
    }

    /// The file that is in the place now, or `nil` when there is none that can be read.
    ///
    /// It equals what ``write(_:)`` returned for as long as nobody has changed the file.
    ///
    /// - Complexity: O(*n*) in the size of the file, which is read.
    public var current: WrittenMaps.File? {
        let path = path
        guard let data = try? Data(contentsOf: URL(filePath: path), options: .mappedIfSafe) else { return nil }
        return Self.file(at: path, with: data)
    }

    /// Returns whether an archive of the game holds a map of this name, which the file would hide.
    ///
    /// - Parameter files: The game's files.
    /// - Returns: `true` if one does.
    public func hidesMap(of files: GameFiles) -> Bool { files.archivesHold("maps/\(map).bsp") }

    /// Writes the file in one step, so that the old one stays whole until the new one is.
    ///
    /// Makes the `maps` folder when it isn't there, but not the game's: a game that was moved gets no new folder.
    ///
    /// - Parameter bytes: The compiled map.
    /// - Returns: The file, for the record.
    /// - Throws: ``MapOutputError`` when it can't be written.
    public func write(_ bytes: [UInt8]) throws(MapOutputError) -> WrittenMaps.File {
        let data = Data(bytes)
        let path = path
        do {
            do {
                try FileManager.default.createDirectory(
                    at: file.deletingLastPathComponent(), withIntermediateDirectories: false)
            } catch CocoaError.fileWriteFileExists {}
            try data.write(to: URL(filePath: path), options: .atomic)
        } catch {
            throw MapOutputError(name: file.lastPathComponent, reason: error.localizedDescription)
        }
        return Self.file(at: path, with: data)
    }

    /// Deletes the file if the app wrote it and nobody has changed it since.
    ///
    /// - Parameter written: The files the app wrote.
    /// - Throws: ``MapOutputError`` when it can't be deleted.
    public func deleteOwn(in written: WrittenMaps) throws(MapOutputError) {
        guard owner(in: written) == .app else { return }
        do { try FileManager.default.removeItem(at: file) } catch {
            throw MapOutputError(name: file.lastPathComponent, reason: error.localizedDescription)
        }
    }

    /// The file's path with links resolved, so that a file is recorded once.
    private var path: String { file.resolvingSymlinksInPath().path(percentEncoded: false) }

    /// Describes a file for the record.
    ///
    /// - Parameters:
    ///   - path: Where it is.
    ///   - data: Its contents.
    /// - Returns: The description.
    private static func file(at path: String, with data: Data) -> WrittenMaps.File {
        let digest = SHA256.hash(data: data).map { String($0, radix: 16) }.joined(separator: ".")
        return WrittenMaps.File(path: path, digest: digest)
    }
}
