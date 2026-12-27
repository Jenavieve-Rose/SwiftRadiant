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

    /// Whether the game joins its arguments into one line and splits it again at spaces and plus signs, so that a name
    /// with one of them has to be in quotation marks.
    var joinsWords = true

    /// How the running game is told about changed entities, or `nil` when it can't be.
    public var live: LiveChanges?

    /// Returns the words to start the game with.
    ///
    /// - Parameters:
    ///   - map: The map's name, without its folder and extension.
    ///   - installation: The folder that holds the game's folders.
    ///   - addOn: The mission pack or mod to play with, or `nil`.
    ///   - changes: The file that tells the game about changed entities, or `nil`. A game without ``live`` gets none.
    /// - Returns: The words, each one an argument by itself, or `nil` when a name has a quotation mark in it, which the
    ///   game has no way to read.
    public func arguments(
        map: String, in installation: URL, addOn: AddOn?, changes: URL? = nil
    ) -> [String]? {
        var path = installation.path(percentEncoded: false)
        if path.count > 1, path.hasSuffix("/") { path.removeLast() }
        let names = [path, addOn?.folder ?? "", map]
        guard !joinsWords || !names.contains(where: { $0.contains("\"") }) else { return nil }
        var words = folderWords + [quoted(path)] + fixedWords + words(for: addOn, quoted: quoted)
        if let live, let changes { words += ["+set", live.variable, quoted(changes.path(percentEncoded: false))] }
        return words + [mapWord, quoted(map)]
    }

    /// Returns the words to start the game with from its own folder, in which it finds its files.
    ///
    /// They are for a Windows program in a bottle, whose starter puts the quotation marks in by itself. The original games
    /// split their line at every plus sign, also between quotation marks.
    ///
    /// - Parameters:
    ///   - map: The map's name, without its folder and extension.
    ///   - addOn: The mission pack or mod to play with, or `nil`.
    /// - Returns: The words, each one an argument by itself, or `nil` when a name has a quotation mark or a plus sign in
    ///   it.
    public func arguments(map: String, addOn: AddOn?) -> [String]? {
        guard !"\(addOn?.folder ?? "")\(map)".contains(where: { "\"+".contains($0) }) else { return nil }
        return fixedWords + words(for: addOn) { $0 } + [mapWord, map]
    }

    /// Returns the words that choose a mission pack or mod.
    ///
    /// - Parameters:
    ///   - addOn: The mission pack or mod, or `nil`.
    ///   - quoted: Puts a name in quotation marks if it needs them.
    /// - Returns: The words, none for the game itself.
    private func words(for addOn: AddOn?, quoted: (String) -> String) -> [String] {
        addOn.map { addOn in addOn.launchFlag.map { [$0] } ?? addOnWords + [quoted(addOn.folder)] } ?? []
    }

    /// Puts a name in quotation marks if the game would split it otherwise.
    ///
    /// - Parameter word: The name.
    /// - Returns: The name for the game's line.
    private func quoted(_ word: String) -> String {
        let isPlain = word.unicodeScalars.allSatisfy {
            CharacterSet.alphanumerics.contains($0) || "/._-".unicodeScalars.contains($0)
        }
        return joinsWords && !isPlain ? "\"\(word)\"" : word
    }
}
