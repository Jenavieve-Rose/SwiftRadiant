// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation

/// A builder of PAK archives for tests.
///
/// ```swift
/// var pack = PackBuilder()
/// pack.add("maps/start.bsp", "bytes")
/// try workspace.write(pack.data, to: "id1/pak0.pak")
/// ```
public struct PackBuilder: Sendable {
    /// The files so far: the name, where the contents lie, and their size.
    private var entries: [(name: String, offset: Int, size: Int)] = []

    /// The files' contents, one after another.
    private var contents = Data()

    /// Creates an empty archive.
    public init() {}

    /// Adds a file.
    ///
    /// - Parameters:
    ///   - name: The file's path in the game.
    ///   - text: The contents.
    public mutating func add(_ name: String, _ text: String) { add(name, Data(text.utf8)) }

    /// Adds a file.
    ///
    /// - Parameters:
    ///   - name: The file's path in the game.
    ///   - bytes: The contents.
    public mutating func add(_ name: String, _ bytes: Data) {
        entries.append((name, 12 + contents.count, bytes.count))
        contents.append(bytes)
    }

    /// Adds a directory entry without contents of its own, for damaged archives.
    ///
    /// - Parameters:
    ///   - name: The file's path in the game.
    ///   - offset: Where the entry says the contents lie.
    ///   - size: How large it says they are.
    public mutating func addEntry(_ name: String, offset: Int, size: Int) { entries.append((name, offset, size)) }

    /// The archive's bytes.
    public var data: Data {
        var file = ByteBuilder()
        file.append(bytes: "PACK".utf8)
        file.append(Int32(12 + contents.count))
        file.append(Int32(64 * entries.count))
        file.append(bytes: contents)
        for entry in entries {
            file.append(text: entry.name, paddedTo: 56)
            file.append(Int32(entry.offset))
            file.append(Int32(entry.size))
        }
        return file.data
    }
}
