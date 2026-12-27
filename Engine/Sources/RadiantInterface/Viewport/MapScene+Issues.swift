// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Observation
import RadiantEditor
import RadiantFileSystem
import RadiantGames
import RadiantScripts

/// Looking for issues beside the editor.
extension MapScene {
    /// Looks for issues after each change until the task is cancelled.
    ///
    /// A drag is looked at when it ends. All the work is done away from the main actor.
    ///
    /// - Parameter files: The game's files, for its scripts.
    func followIssues(files: GameFiles) async {
        var checker = IssueChecker()
        let profile = session.profile
        let commands =
            profile.features.contains(.scripts) ? try? ScriptCommands.bundled(named: profile.id.rawValue) : nil
        let changes = Observations { [weak self] in
            IssueSource(
                version: self?.session.settledVersion, missingTextures: self?.missingTextures,
                shaderProblems: self?.shaderProblems, looks: self?.looksNumber, map: self?.session.fileURL,
                scripts: self?.scriptRevision, leak: self?.leakFact, isLoading: self?.progress != nil)
        }
        for await change in changes {
            // While the map opens, most textures and models would seem to be missing.
            guard !change.isLoading || issues.isReady else { continue }
            let looks = looks
            let scripts = commands.map { commands in
                Self.scripts(of: change.map, commands: commands, revision: change.scripts ?? 0, files: files)
            }
            let facts = IssueFacts(
                catalog: looks?.catalog, missingTextures: missingTextures, shaderProblems: shaderProblems,
                scripts: scripts, slidWalls: tools.slidWalls(), leak: change.leak,
                missingModel: { looks?.missingModel(of: $0) })
            let version = session.settledVersion
            issues.update(await checker.check(session.settledDocument, facts: facts), version: version)
            if !issues.awaited.isEmpty, !tools.isActing { fix(issues.issues(withIDs: issues.awaited)) }
        }
    }

    /// Repairs issues, or, when the map has changed since they were found, those that are still there after the next look.
    ///
    /// Otherwise a fix could take away a key that was just put right, or the last of two equal brushes.
    ///
    /// - Parameter issues: The issues.
    func fix(_ issues: [MapIssue]) {
        guard self.issues.version == session.settledVersion else {
            self.issues.awaited = Set(issues.map(\.id))
            return
        }
        self.issues.awaited = []
        if !issues.isEmpty { tools.fix(issues) }
    }

    /// Returns the scripts that a map can run.
    ///
    /// A script beside the map's file comes before the game's, so that one that isn't in the game yet counts too.
    ///
    /// - Parameters:
    ///   - map: The map's file, or `nil` for one that was never saved.
    ///   - commands: The game's commands.
    ///   - revision: A number that is another one when the scripts may have changed.
    ///   - files: The game's files.
    /// - Returns: The scripts.
    static func scripts(of map: URL?, commands: ScriptCommands, revision: Int, files: GameFiles) -> ScriptFacts {
        let folder = map?.deletingLastPathComponent()
        let level = map.map { "maps/\($0.deletingPathExtension().lastPathComponent).scr" }
        return ScriptFacts(level: level, commands: commands, revision: revision) { path in
            let words = path.split(separator: "/")
            if let folder, words.count == 2, words[0].lowercased() == "maps", words[1] != "..",
                let contents = try? Data(contentsOf: folder.appending(path: words[1]))
            {
                return Array(contents)
            }
            return try? files.contents(of: path)
        }
    }

    /// What the issues depend on.
    private struct IssueSource: Equatable, Sendable {
        /// The number of the map's version, without the steps of a drag.
        let version: Int?

        /// The textures that the game doesn't have.
        let missingTextures: Set<String>?

        /// What is wrong in textures' shaders.
        let shaderProblems: [String: [String]]?

        /// How often the entities' looks changed.
        let looks: Int?

        /// The map's file, which names its script.
        let map: URL?

        /// The number of the scripts' version.
        let scripts: Int?

        /// The leak that the last compile found.
        let leak: IssueFacts.Leak?

        /// Whether the map is still being opened, or textures are.
        let isLoading: Bool
    }
}
