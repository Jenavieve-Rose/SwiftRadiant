// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SP_target_speaker`, Quake II's game/g_target.c and Quake III's code/game/g_target.c
public import RadiantFileSystem

/// Which sounds a game has, and how its maps play one.
///
/// Every game keeps its sounds in the folder `sound`. The editor lists them without it, so `sound/world/wind.wav` is
/// `world/wind.wav` everywhere else.
///
/// ```swift
/// let names = profile.sounds.names(in: files)
/// if let speaker = profile.sounds.speaker { add(speaker, noise: profile.sounds.value(for: names[0])) }
/// ```
public struct SoundSource: Hashable, Sendable {
    /// The folder of every game's sounds, with its slash.
    public static let folder = "sound/"

    /// The key of a speaker that names its sound.
    public static let key = "noise"

    /// The endings of the files that the game can play, in lower case.
    public let endings: [String]

    /// The class of the entity that plays any sound, or `nil` when the game has none.
    public let speaker: String?

    /// Whether a speaker's key begins with ``folder``, which Quake II's engine adds by itself.
    public let namesFolder: Bool

    /// Returns the names of a game's sounds.
    ///
    /// - Parameter files: The game's files.
    /// - Returns: The names in lower case and in order, without ``folder``.
    /// - Complexity: O(*n* log *n*), where *n* is the number of the game's files.
    public func names(in files: GameFiles) -> [String] {
        files.records(under: Self.folder, endingIn: endings).map { String($0.path.dropFirst(Self.folder.count)) }
    }

    /// Returns what a speaker's key says for a sound.
    ///
    /// - Parameter name: The sound's name, without ``folder``.
    /// - Returns: The value of ``key``.
    public func value(for name: String) -> String { namesFolder ? Self.folder + name : name }
}
