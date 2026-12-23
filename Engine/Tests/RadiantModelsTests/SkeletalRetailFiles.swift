// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `ForEachEntry` and `ReadData` in the reference's `tests/unit/ModelTests.cpp`
import Foundation
import RadiantFileSystem
import RadiantFoundation
import RadiantTestSupport

/// The retail paks opened for the model tests: every pak's own entries, and the winning copy of each file.
///
/// The reference's model tests walk the entries of every pak (a model patched in `pak4.pk3` is counted in
/// `pak0.pk3` too) and read named files with later paks winning, so both views are here.
struct SkeletalRetailFiles: Sendable {
    /// One file in one pak.
    struct Entry: Sendable {
        /// The pak, as an index into ``SkeletalRetailFiles/paks``.
        let pak: Int

        /// The entry in that pak.
        let entry: ZipEntry

        /// The file's path in the pak, as stored.
        var name: String { entry.name }
    }

    /// The `.pk3` files of the `fakk` folder, in name order, so that later ones win.
    let paks: [ZipArchive]

    /// Opens the `.pk3` files in the folder that ``RetailData/directory`` names.
    ///
    /// - Throws: An error when there is no retail data or a pak can't be opened.
    init() throws {
        guard let fakk = RetailData.directory?.resolvingSymlinksInPath() else {
            throw MalformedDataError(file: "retail data", section: "folder", offset: 0, reason: "not found")
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: fakk.path)
            .filter { $0.lowercased().hasSuffix(".pk3") }.sorted()
        paks = try names.map { name throws(MalformedDataError) in
            try ZipArchive(at: fakk.appending(path: name), name: name)
        }
    }

    /// Returns every file with an extension in every pak, in pak order.
    ///
    /// - Parameter fileExtension: The extension in lower case, without its dot.
    /// - Returns: The entries.
    func entries(withExtension fileExtension: String) -> [Entry] {
        paks.enumerated().flatMap { index, pak in
            pak.entries.filter { $0.name.lowercased().hasSuffix(".\(fileExtension)") }
                .map { Entry(pak: index, entry: $0) }
        }
    }

    /// Returns the bytes of one pak's copy of a file.
    ///
    /// - Parameter entry: The entry.
    /// - Returns: The bytes.
    /// - Throws: ``MalformedDataError`` when the entry can't be read.
    func contents(of entry: Entry) throws(MalformedDataError) -> [UInt8] {
        try paks[entry.pak].contents(of: entry.entry)
    }

    /// Returns the bytes of the last pak's copy of a file, matching its path without regard to case.
    ///
    /// - Parameter path: The game path.
    /// - Returns: The bytes, or `nil` when no pak has the file.
    /// - Throws: ``MalformedDataError`` when the entry can't be read.
    func contents(atPath path: String) throws(MalformedDataError) -> [UInt8]? {
        let key = path.lowercased()
        for pak in paks.reversed() {
            if let entry = pak.entries.first(where: { $0.name.lowercased() == key }) {
                return try pak.contents(of: entry)
            }
        }
        return nil
    }
}
