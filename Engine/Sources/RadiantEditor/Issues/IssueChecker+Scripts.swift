// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantMap
import RadiantScripts

/// What is wrong with the scripts that a map runs.
extension IssueChecker {
    /// Returns the labels that entities name and that aren't there, and the mistakes in scripts and `script` keys.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - facts: The game's scripts.
    /// - Returns: The issues.
    mutating func scriptIssues(of document: MapDocument, facts: ScriptFacts) -> [MapIssue] {
        var checker = checker(of: document, facts: facts)
        let hasLevel = !checker.level.isEmpty
        var commands: [String: ScriptCommands.Command?] = [:]
        var labels = SharedIssues(.missingLabel)
        var issues: [MapIssue] = []
        for entity in document.entities {
            for pair in entity.pairs where !pair.value.isEmpty {
                let command = commands[pair.key] ?? facts.commands[pair.key]
                commands[pair.key] = .some(command)
                if hasLevel, let command, command.takesLabel || command.takesLabelFromEntity {
                    if command.canLackLabel, pair.value.lowercased() == "null" { continue }
                    if let problem = checker.problem(withLabel: pair.value) { labels.add(problem, entity.id) }
                } else if entity.id != document.world?.id, pair.key.lowercased() == "script" {
                    issues += checker.problems(inKey: pair.value).enumerated().map { index, problem in
                        MapIssue(
                            .scriptProblem, of: entity.id, part: "\(index)", text: "\(entity.className): \(problem)")
                    }
                }
            }
        }
        // The entities' labels can name more scripts, so these come last.
        if hasLevel {
            let folder = checker.level.prefix { $0 != "/" } + "/"
            for problem in checker.problems {
                let file = problem.file.hasPrefix(folder) ? String(problem.file.dropFirst(folder.count)) : problem.file
                let text = "\(file), line \(problem.line): \(problem.message)"
                issues.append(MapIssue(.scriptProblem, named: text, objects: [], text: text))
            }
        }
        scripts = (checker, facts.revision)
        return labels.issues + issues
    }

    /// Returns the checker of the map's scripts, which has read them unless they may have changed.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - facts: The game's scripts.
    /// - Returns: The checker. Its script has no path when the map has none.
    private func checker(of document: MapDocument, facts: ScriptFacts) -> ScriptChecker {
        let named = document.world.flatMap { world in world.spelling(of: "script").flatMap(world.value(forKey:)) }
        let level = named.flatMap { $0.isEmpty ? nil : "maps/\($0)" } ?? facts.level ?? ""
        if var known = scripts, known.revision == facts.revision, known.checker.level == level {
            known.checker.startOver()
            return known.checker
        }
        return ScriptChecker(level: level, commands: facts.commands, read: facts.read)
    }
}
