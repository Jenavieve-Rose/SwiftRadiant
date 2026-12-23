// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation

/// How to start a game on a map.
///
/// The original engines take the same words as the ports built on them, so one set of words serves whichever
/// program the mapper picks.
///
/// ```swift
/// let words = profile.launch.arguments(map: "swamp1", in: installation, addOn: nil)
/// ```
public struct LaunchSettings: Equatable, Sendable {
    /// The words before the folder that holds the game's folders.
    let folderWords: [String]

    /// The words before a mod's folder name.
    let addOnWords: [String]

    /// Words that are always given.
    let fixedWords: [String]

    /// The word before the map's name.
    let mapWord: String

    /// Returns the words to start the game with.
    ///
    /// - Parameters:
    ///   - map: The map's name, without its folder and extension.
    ///   - installation: The folder that holds the game's folders.
    ///   - addOn: The mission pack or mod to play with, or `nil`.
    /// - Returns: The words, each one an argument by itself.
    public func arguments(map: String, in installation: URL, addOn: AddOn?) -> [String] {
        var path = installation.path(percentEncoded: false)
        if path.count > 1, path.hasSuffix("/") { path.removeLast() }
        let addOnArguments = addOn.map { $0.launchFlag.map { [$0] } ?? addOnWords + [$0.folder] } ?? []
        return folderWords + [path] + fixedWords + addOnArguments + [mapWord, map]
    }
}
