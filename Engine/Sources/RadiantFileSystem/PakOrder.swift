// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `paksort` and the merge in `FS_AddGameDirectory`, in the reference's `files.cpp`
import RadiantFoundation

/// The order a game folder's archives and `.pk3dir` folders go in, the first one lowest.
///
/// Names compare letter by letter ignoring case, with `\` as `/`, but a run of digits compares by its value,
/// so `pak2.pk3` comes before `pak10.pk3`. The retail game's `pak0`, `pak1`, `pak4` and `pak5` go in that order,
/// each overriding those before it.
///
/// ```swift
/// PakOrder.compare("pak2.pk3", "pak10.pk3") < 0 // true
/// ```
enum PakOrder {
    /// Something in a game folder that holds game files.
    enum Item: Equatable {
        /// An archive, by its file name.
        case archive(String)

        /// A `.pk3dir` folder, by its name.
        case folder(String)

        /// The file or folder name.
        var name: String {
            switch self {
            case .archive(let name), .folder(let name): name
            }
        }
    }

    /// Compares two names as `paksort` does.
    ///
    /// - Parameters:
    ///   - first: A name.
    ///   - second: Another name.
    /// - Returns: A negative number if `first` goes first, a positive one if `second` does, and zero if neither.
    static func compare(_ first: String, _ second: String) -> Int {
        let one = first.gameBytes
        let other = second.gameBytes
        var (index, otherIndex) = (0, 0)
        while index < one.count, otherIndex < other.count {
            if isDigit(one[index]), isDigit(other[otherIndex]) {
                let run = digitRun(in: one, from: index)
                let otherRun = digitRun(in: other, from: otherIndex)
                if run.count != otherRun.count { return run.count < otherRun.count ? -1 : 1 }
                if let difference = zip(run, otherRun).first(where: { $0 != $1 }) {
                    return Int(difference.0) - Int(difference.1)
                }
                (index, otherIndex) = (run.endIndex, otherRun.endIndex)
                continue
            }
            let (letter, otherLetter) = (folded(one[index]), folded(other[otherIndex]))
            if letter != otherLetter { return letter < otherLetter ? -1 : 1 }
            (index, otherIndex) = (index + 1, otherIndex + 1)
        }
        return Int(one.indices.contains(index) ? one[index] : 0)
            - Int(other.indices.contains(otherIndex) ? other[otherIndex] : 0)
    }

    /// Puts archives and folders in order, each list sorted and then the two merged as the reference merges them.
    ///
    /// Where an archive and a folder compare equal, the folder goes first.
    ///
    /// - Parameters:
    ///   - archives: The archives.
    ///   - folders: The `.pk3dir` folders.
    /// - Returns: All of them, lowest first.
    static func merged(archives: [Item], folders: [Item]) -> [Item] {
        let archives = archives.sorted { compare($0.name, $1.name) < 0 }
        let folders = folders.sorted { compare($0.name, $1.name) < 0 }
        var (archiveIndex, folderIndex) = (0, 0)
        var items: [Item] = []
        while archiveIndex < archives.count || folderIndex < folders.count {
            let takesArchive =
                folderIndex == folders.count
                || (archiveIndex < archives.count
                    && compare(archives[archiveIndex].name, folders[folderIndex].name) < 0)
            if takesArchive {
                items.append(archives[archiveIndex])
                archiveIndex += 1
            } else {
                items.append(folders[folderIndex])
                folderIndex += 1
            }
        }
        return items
    }

    /// The run of digits starting at a position, without leading zeros unless the run is all zeros.
    ///
    /// - Parameters:
    ///   - bytes: The name's bytes.
    ///   - start: Where the run starts.
    /// - Returns: The run's digits from its first significant one, as a slice of `bytes`.
    private static func digitRun(in bytes: [UInt8], from start: Int) -> ArraySlice<UInt8> {
        var first = start
        while bytes[first] == UInt8(ascii: "0"), first + 1 < bytes.count, isDigit(bytes[first + 1]) { first += 1 }
        var end = first
        while end < bytes.count, isDigit(bytes[end]) { end += 1 }
        return bytes[first..<end]
    }

    /// Returns `true` if a byte is an ASCII digit; otherwise, `false`.
    ///
    /// - Parameter byte: The byte.
    /// - Returns: `true` for `0` to `9`.
    private static func isDigit(_ byte: UInt8) -> Bool { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) }

    /// A byte as the comparison sees it: lowercase, with `\` as `/`.
    ///
    /// - Parameter byte: The byte.
    /// - Returns: The byte to compare.
    private static func folded(_ byte: UInt8) -> UInt8 {
        byte == UInt8(ascii: "\\") ? UInt8(ascii: "/") : byte.lowercasedASCII
    }
}
