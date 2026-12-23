// SPDX-License-Identifier: GPL-2.0-or-later

/// Why a folder can't be used as a game's.
///
/// ```swift
/// do { try GameInstallation(of: profile, at: folder) } catch { show(error.explanation) }
/// ```
public enum GameFolderProblem: Error, Equatable, Sendable {
    /// There is nothing at the path.
    case missing

    /// It is a file.
    case notAFolder

    /// It neither is nor holds the folder of this name, which has the game's files.
    case noBaseFolder(String)

    /// The base folder of this name has no archive that the game would open.
    case noArchives(String)

    /// The archives lack a file that every copy of the full game has, so they are a demo's or another game's.
    case missingFile(String)

    /// It is this other game's folder.
    case anotherGame(GameID)

    /// What is wrong, in a sentence for people.
    public var explanation: String {
        switch self {
        case .missing: "The folder isn’t there. It may have moved, or its disk may not be connected."
        case .notAFolder: "This is a file. Choose the folder the game is in."
        case .noBaseFolder(let name): "There is no “\(name)” folder here, which holds the game’s files."
        case .noArchives(let name): "The “\(name)” folder has none of the game’s archives in it."
        case .missingFile(let path): "The full game has the file “\(path)”, and this copy doesn’t. It may be a demo."
        case .anotherGame(let game): "This is the folder of \(GameProfile.profile(for: game).name)."
        }
    }
}
