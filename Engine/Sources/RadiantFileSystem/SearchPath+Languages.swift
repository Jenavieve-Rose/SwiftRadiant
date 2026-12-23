// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `FS_AddLanguagePak` and its calls in `FS_AddGameDirectory`, in the reference's `files.cpp`
import Foundation
import RadiantFoundation

/// Where a game folder's language archive goes while its archives are added.
///
/// A Windows disc has a `pak1.pk3` for each language in `fakk/enu`, `fakk/deu` and so on, and the retail
/// installer copies the chosen one to `fakk/pak1.pk3`. The archive `fs_language` names is searched just above
/// `pak1.pk3`. A folder without `pak1.pk3` (a disc's `fakk` used as it is) gets the chosen one in its place, or
/// else English, or else the first language there is. The Mac release has neither, and gets nothing.
struct LanguageArchives {
    /// The language folders, in the order the fallback tries them.
    static let languages = ["enu", "deu", "fra", "ita", "esp", "rus"]

    /// The game folder the archives are in.
    let folder: GameFolder

    /// The language folder `fs_language` names, or empty.
    let chosen: String

    /// Whether `pak0.pk3` has been added.
    private var hasBase = false

    /// Whether the language archive's turn has come and gone.
    fileprivate(set) var isDone = false

    /// Creates the state for one game folder.
    ///
    /// - Parameters:
    ///   - folder: The game folder.
    ///   - chosen: The language folder `fs_language` names, or empty.
    init(folder: GameFolder, chosen: String) {
        self.folder = folder
        self.chosen = chosen
    }

    /// Returns `true` if the language archive is due before an archive; otherwise, `false`.
    ///
    /// - Parameter name: The archive about to be added.
    /// - Returns: `true` if `pak0.pk3` is in, the language archive isn't, and the name sorts after `pak1.pk3`.
    func goesBefore(_ name: String) -> Bool {
        hasBase && !isDone && Self.compareCaseless(name, "pak1.pk3") > 0
    }

    /// Notes an archive that was added.
    ///
    /// - Parameter name: The archive's file name.
    /// - Returns: `true` if it was `pak1.pk3`, so the chosen language archive goes above it.
    mutating func loaded(_ name: String) -> Bool {
        if name.matchesIgnoringCase("pak0.pk3") { hasBase = true }
        return name.matchesIgnoringCase("pak1.pk3")
    }

    /// Whether the language archive still has to go in once every archive is added.
    var isStillDue: Bool { hasBase && !isDone }

    /// Compares two names byte by byte ignoring ASCII case, as `Q_stricmp` does.
    ///
    /// - Parameters:
    ///   - first: A name.
    ///   - second: Another name.
    /// - Returns: The difference of the first bytes that differ, or zero.
    private static func compareCaseless(_ first: String, _ second: String) -> Int {
        let (one, other) = (first.gameBytes.map(\.lowercasedASCII), second.gameBytes.map(\.lowercasedASCII))
        for (byte, otherByte) in zip(one + [0], other + [0]) where byte != otherByte {
            return Int(byte) - Int(otherByte)
        }
        return 0
    }

    /// Returns `true` if a language names a folder inside the game folder; otherwise, `false`
    /// (`FS_InvalidGameDir`).
    ///
    /// - Parameter name: The language.
    /// - Returns: `false` for `.`, `..` and anything with a separator.
    static func isValid(_ name: String) -> Bool {
        name != "." && name != ".." && !name.contains("/") && !name.contains("\\")
    }
}

extension SearchPath {
    /// Adds the language archive, if there is one, in front of the other places.
    ///
    /// - Parameters:
    ///   - languages: The game folder's language state, which is marked done.
    ///   - fallingBack: Whether to take English or the first language there is when the chosen one isn't there.
    ///   - archives: The archives opened ahead.
    mutating func addLanguageArchive(
        _ languages: inout LanguageArchives, fallingBack: Bool, archives: OpenedArchives
    ) {
        languages.isDone = true
        let folder = languages.folder
        var chosen = languages.chosen
        if !chosen.isEmpty, !LanguageArchives.isValid(chosen) {
            notices.append("The language '\(chosen)' is not a folder's name, so it is ignored.")
            chosen = ""
        }
        if !chosen.isEmpty {
            if addArchive(of: chosen, in: folder, archives: archives) { return }
            notices.append("There is no \(folder.name)/\(chosen)/pak1.pk3 for the language '\(chosen)'.")
        }
        guard fallingBack else { return }
        for language in LanguageArchives.languages where addArchive(of: language, in: folder, archives: archives) {
            notices.append("There is no \(folder.name)/pak1.pk3, so \(folder.name)/\(language)/pak1.pk3 is used.")
            return
        }
    }

    /// Adds one language folder's `pak1.pk3` if it is there and can be read.
    ///
    /// - Parameters:
    ///   - language: The language folder.
    ///   - folder: The game folder.
    ///   - archives: The archives opened ahead.
    /// - Returns: `true` if the archive was added.
    private mutating func addArchive(of language: String, in folder: GameFolder, archives: OpenedArchives) -> Bool {
        let name = "\(language)/pak1.pk3"
        guard folder.url.appending(path: name.diskText).isFile else { return false }
        return add(archiveNamed: name, in: folder, archives: archives)
    }
}
