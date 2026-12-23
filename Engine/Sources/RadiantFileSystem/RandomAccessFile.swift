// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation

/// A file that stays open and is read from any position, by any number of tasks at once.
///
/// An archive keeps one for as long as it is mounted, so replacing the file on disk can't mix two versions. The
/// file is mapped into memory when it opens, so a read is a copy out of the mapping: no lock, no shared file
/// position and no system call, and readers never wait for each other. It is a class so that copies of an
/// archive share one mapping, which goes away with the last archive that uses it.
///
/// ```swift
/// let file = try RandomAccessFile(at: url, name: "fakk/pak0.pk3")
/// let signature = try file.read(at: 0, count: 4, for: "header")
/// ```
final class RandomAccessFile: Sendable {
    /// The file's name for error messages.
    let name: String

    /// The file's size in bytes when it was opened.
    let size: Int

    /// The file's bytes, mapped from the disk and never changed.
    private let bytes: Data

    /// Opens a file.
    ///
    /// - Parameters:
    ///   - url: The file's location.
    ///   - name: The file's name for error messages.
    /// - Throws: `MalformedDataError` when the file can't be opened or mapped.
    init(at url: URL, name: String) throws(MalformedDataError) {
        do {
            bytes = try Data(contentsOf: url, options: .alwaysMapped)
            size = bytes.count
            self.name = name
        } catch {
            throw MalformedDataError(file: name, offset: 0, reason: "can't be opened")
        }
    }

    /// Reads part of the file.
    ///
    /// - Parameters:
    ///   - offset: The distance in bytes from the start of the file to the part.
    ///   - count: The part's size in bytes.
    ///   - section: The part's name, for error messages.
    /// - Returns: Exactly `count` bytes, indexed from 0.
    /// - Throws: `MalformedDataError` when the part does not lie inside the file.
    func read(at offset: Int, count: Int, for section: String) throws(MalformedDataError) -> Data {
        guard offset >= 0, count >= 0, offset <= size, count <= size - offset else {
            throw MalformedDataError(
                file: name, section: section, offset: offset, reason: "\(count) bytes lie outside its \(size) bytes")
        }
        let start = bytes.startIndex + offset
        return bytes.subdata(in: start..<(start + count))
    }
}
