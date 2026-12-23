// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `COM_AddGameDirectory`, Quake's common.c, and `FS_AddGameDirectory`, Quake II's and Quake III's files.c
// and the reference's `files.cpp`

/// Which archives an engine opens in a game folder, and what it searches first.
///
/// The original engines differ, and a texture replaced by a later archive looks right in the editor only if the
/// editor searches as the game does. A game's profile names its rule, and ``GameFolders`` carries it.
///
/// ```swift
/// let folders = GameFolders(roots: [installation], games: ["id1"], archives: .packsInSequence)
/// ```
public enum ArchiveRule: Equatable, Sendable {
    /// Every PK3, a run of digits in its name compared by value, with loose files searched before archives.
    ///
    /// F.A.K.K.² uses it. It also reads `.pk3dir` folders and the language archives of a F.A.K.K.² disc.
    case zipsByNumber

    /// Every PK3 in alphabetical order, searched before loose files.
    ///
    /// Quake III uses it, so there `pak10.pk3` comes below `pak2.pk3`.
    case zipsByName

    /// `pak0.pak`, `pak1.pak` and so on up to the first that is missing, searched before loose files.
    ///
    /// Quake uses it, so an archive after a gap in the numbers is never opened.
    case packsInSequence

    /// `pak0.pak` to `pak9.pak`, whichever are there, searched before loose files.
    ///
    /// Quake II uses it.
    case tenPacks
}
