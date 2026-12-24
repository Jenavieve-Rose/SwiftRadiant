// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: game/fgame/scriptmaster.cpp (ScriptThread::ProcessCommand), game/fgame/gamescript.cpp (ScriptLibrarian)
import RadiantFoundation

/// Looks for mistakes in the scripts that a map runs.
///
/// It starts with the map's own script and goes on to those that it names. It reports only what is certainly wrong, so
/// it says nothing about entities, which other scripts and the game can make, nor about values of variables.
///
/// ```swift
/// var checker = ScriptChecker(level: "maps/cemetery.scr", commands: commands) { files.contents(of: $0) }
/// for problem in checker.problems { print(problem.file, problem.line, problem.message) }
/// ```
public struct ScriptChecker: Sendable {
    /// The path of the map's own script.
    public let level: String

    /// The commands of the game.
    private let commands: ScriptCommands

    /// Returns the contents of a file of the game, or `nil` when there is none at the path.
    private let read: @Sendable (String) -> [UInt8]?

    /// The scripts that were read, and `nil` for those that aren't there.
    private var scripts: [String: Script?] = [:]

    /// The scripts that the map runs, in the order they were found.
    private var order: [String] = []

    /// How many of them were checked.
    private var checkedCount = 0

    /// What was found in those.
    private var found: [ScriptProblem] = []

    /// What is wrong in each script that was looked at, and the scripts that it names.
    private var results: [String: (problems: [ScriptProblem], named: [String])] = [:]

    /// The scripts that the one that is looked at now names.
    private var named: [String] = []

    /// Creates a checker.
    ///
    /// Nothing is read before it is asked for something.
    ///
    /// - Parameters:
    ///   - level: The path of the map's own script.
    ///   - commands: The commands of the game.
    ///   - read: Returns the contents of a file of the game, or `nil` when there is none at the path.
    public init(level: String, commands: ScriptCommands, read: @escaping @Sendable (String) -> [UInt8]?) {
        self.level = level
        self.commands = commands
        self.read = read
    }

    /// Forgets which scripts the entities name, but not what is in the scripts.
    ///
    /// Call it before the labels of a changed map are asked for with ``problem(withLabel:)``. ``problems`` then leaves
    /// out the scripts that nothing names any more.
    public mutating func startOver() { (order, checkedCount, found) = ([], 0, []) }

    /// Whether the map has a script of its own.
    public var hasLevelScript: Bool { mutating get { script(level) != nil } }

    /// What is wrong in the map's script and in those that it or an entity names, by file and line.
    ///
    /// Ask for the entities' labels first with ``problem(withLabel:)``: a script that only they name is checked then too.
    public var problems: [ScriptProblem] {
        mutating get {
            if hasLevelScript, !order.contains(level) { order.append(level) }
            // Each can name more scripts.
            while checkedCount < order.count {
                let path = order[checkedCount]
                checkedCount += 1
                let result = result(of: path)
                found += result.problems
                for path in result.named where !order.contains(path) { order.append(path) }
            }
            return found
        }
    }

    /// Returns what is wrong in a script and what it names, which is worked out once.
    ///
    /// - Parameter path: The script's path.
    /// - Returns: The problems, and the paths of the scripts that it names.
    private mutating func result(of path: String) -> (problems: [ScriptProblem], named: [String]) {
        if let known = results[path] { return known }
        named = []
        let problems = script(path).map { problems(in: $0) } ?? []
        results[path] = (problems, named)
        return (problems, named)
    }

    /// Returns what is wrong in a script.
    ///
    /// - Parameter script: The script.
    /// - Returns: The problems in the order of the lines.
    private mutating func problems(in script: Script) -> [ScriptProblem] {
        var problems = script.problems
        for line in script.lines where Script.name(ofLabel: line.words[0]) == nil {
            if let message = problem(with: line.words.prefix(Script.maximumWordCount), in: script) {
                problems.append(ScriptProblem(file: script.file, line: line.number, message: message))
            }
        }
        if let last = script.lines.last, !["end", "goto", "terminate"].contains(last.words[0].lowercasedASCII) {
            let message = "The script needs “end” after this line, or the game stops here"
            problems.append(ScriptProblem(file: script.file, line: last.number, message: message))
        }
        return problems.enumerated().sorted { ($0.element.line, $0.offset) < ($1.element.line, $1.offset) }
            .map(\.element)
    }

    // MARK: Labels

    /// Returns what is wrong with a label that an entity of the map names.
    ///
    /// - Parameter label: The label, which can name its script: `file.scr::label`.
    /// - Returns: What is wrong, or `nil` when there is such a label.
    public mutating func problem(withLabel label: String) -> String? { problem(withLabel: label, in: nil) }

    /// Returns what is wrong with a label.
    ///
    /// A thread looks for its label in the script that it reads. Most entities look in the map's own, and some in
    /// either.
    ///
    /// - Parameters:
    ///   - label: The label, which can name its script.
    ///   - current: The script that names it, or `nil` for an entity.
    ///   - only: Whether the map's own script doesn't count.
    /// - Returns: What is wrong, or `nil` when nothing is, or nobody can tell.
    private mutating func problem(withLabel label: String, in current: Script?, only: Bool = false) -> String? {
        if let range = label.firstRange(of: "::") {
            let file = String(label[..<range.lowerBound]).replacing("\\", with: "/")
            // Another command says which script this is.
            if file == "dialog" { return nil }
            let path = file.contains("/") ? file : folder + file
            guard let script = script(path) else { return "The game has no script “\(path)”" }
            if current == nil {
                // The map's own comes first in the list.
                if order.isEmpty, hasLevelScript { order.append(level) }
                if !order.contains(path) { order.append(path) }
            } else {
                named.append(path)
            }
            let name = String(label[range.upperBound...])
            return script.hasLabel(name) ? nil : Self.missing(name, in: [script]) + " in \(path)"
        }
        let own = only ? nil : script(level)
        let places = [current, own].compactMap(\.self)
        if places.isEmpty { return "The game has no script “\(level)”" }
        return places.contains { $0.hasLabel(label) } ? nil : Self.missing(label, in: places)
    }

    /// Returns what to say of a label that isn't there.
    ///
    /// - Parameters:
    ///   - label: The label.
    ///   - scripts: Where it was looked for.
    /// - Returns: What is wrong, with the label that was probably meant.
    private static func missing(_ label: String, in scripts: [Script]) -> String {
        let small = label.lowercasedASCII
        let similar = scripts.lazy.flatMap(\.labels.keys).filter { $0.lowercasedASCII == small }.min()
        return "There is no label “\(label)”" + (similar.map { ", but there is “\($0)”" } ?? "")
    }

    /// The folder of the map's script, where the game looks for a script without one.
    private var folder: String { level.lastIndex(of: "/").map { String(level[...$0]) } ?? "" }

    /// Returns a script, and reads it if it is the first time.
    ///
    /// - Parameter path: Its path.
    /// - Returns: The script, or `nil` when the game has none there.
    private mutating func script(_ path: String) -> Script? {
        if let known = scripts[path] { return known }
        let script = read(path).map { Script(contents: $0, file: path) }
        scripts[path] = .some(script)
        return script
    }

    // MARK: Commands

    /// Who gets a command.
    private enum Receiver {
        /// The thread that runs the script.
        case thread

        /// A variable, or the entities that it names.
        case variable

        /// Entities.
        case entity
    }

    /// Returns what is wrong with a line, or with the command inside another.
    ///
    /// - Parameters:
    ///   - words: The words; at least one.
    ///   - script: The script.
    /// - Returns: What is wrong, or `nil`.
    private mutating func problem(with words: ArraySlice<String>, in script: Script) -> String? {
        guard let first = words.first else { return nil }
        let receiver: Receiver =
            Self.isVariable(first) ? .variable : first.hasPrefix("$") || first.hasPrefix("*") ? .entity : .thread
        if receiver == .thread { return problem(with: words, for: .thread, in: script) }
        if words.count == 1 { return "Nothing says what “\(first)” is to do" }
        return problem(with: words.dropFirst(), for: receiver, in: script)
    }

    /// Returns what is wrong with a command whose receiver is known.
    ///
    /// - Parameters:
    ///   - words: The command's name and its words.
    ///   - receiver: Who gets it.
    ///   - script: The script.
    /// - Returns: What is wrong, or `nil`.
    private mutating func problem(
        with words: ArraySlice<String>, for receiver: Receiver, in script: Script
    ) -> String? {
        guard let name = words.first else { return nil }
        guard let command = commands[name] else { return Self.unknown(name) }
        if receiver == .thread, !command.isForThreads { return "“\(name)” needs an entity before it, such as $name" }
        if receiver == .variable, command.isForVariables, command.name != name {
            return "“\(name)” must be written “\(command.name)” after a variable"
        }
        let arguments = words.dropFirst()
        if command.takesLabel || receiver != .thread && command.takesLabelFromEntity {
            let label = arguments.first ?? ""
            if command.canLackLabel, label.isEmpty || label.lowercasedASCII == "null" { return nil }
            if label.isEmpty { return "“\(name)” needs a label" }
            return Self.isVariable(label) ? nil : problem(withLabel: label, in: script, only: receiver == .thread)
        }
        guard let position = command.nextCommand else { return nil }
        let rest = arguments.dropFirst(position - 1)
        if rest.isEmpty { return "A command is missing after “\(name)”" }
        // Most go to the thread, and can name somebody else.
        return command.isForSameEntity
            ? problem(with: rest, for: receiver, in: script) : problem(with: rest, in: script)
    }

    /// Returns what is wrong with the commands in an entity's `script` key.
    ///
    /// - Parameter text: The key's value, with `\n` between the commands. All of them are for the entity.
    /// - Returns: What is wrong, for each command that is.
    public func problems(inKey text: String) -> [String] {
        text.replacing("\\n", with: "\n").split(separator: "\n").compactMap { line in
            guard let name = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).first.map(String.init) else {
                return nil
            }
            if name.contains(":") {
                return "The label “\(Script.name(ofLabel: name) ?? name)” does nothing in a key"
            }
            return commands[name] == nil ? Self.unknown(name) : nil
        }
    }

    // MARK: Words

    /// Returns what to say of a command that the game doesn't have.
    ///
    /// - Parameter name: The command.
    /// - Returns: What is wrong.
    private static func unknown(_ name: String) -> String { "“\(name)” isn’t a command" }

    /// Returns whether a word is a variable: a group's name, a dot and a name.
    ///
    /// - Parameter word: The word.
    /// - Returns: `true` for a word such as `local.count`; otherwise, `false`.
    private static func isVariable(_ word: String) -> Bool {
        word.firstIndex(of: ".").map { ["game", "level", "local", "parm"].contains(word[..<$0]) } ?? false
    }
}
