// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

/// The keys, flags and general text found in the lines of a `QUAKED` comment.
///
/// The original editors showed these lines as they are. Their form was never fixed, so this knows the ways that id,
/// Ritual and mod makers write them, and leaves every line it doesn't recognise in ``help``:
///
/// - `"speed"  movement speed (100 default)`, `"speed" : movement speed` and `speed = movement speed` name a key;
/// - `START_OPEN  begins open` names a flag, if the header has it;
/// - `1) stone` and `1 = stone` are choices for the key named last;
/// - a line that begins with space goes on with the key or flag above it;
/// - `model="models/flag.md3"` names a model to show, as ``EntityModel`` says.
struct QuakedBody {
    /// What the last line named, which the next one can go on with.
    private enum Subject {
        /// Nothing.
        case none

        /// The key at a position in ``QuakedBody/keys``.
        case key(Int)

        /// The flag at a position in ``QuakedBody/flags``.
        case flag(Int)
    }

    /// The general text.
    private(set) var help = ""

    /// The keys, in the order they are named.
    private(set) var keys: [EntityKey] = []

    /// The header's flags, with what the lines say about them.
    private(set) var flags: [EntityFlag]

    /// The models to show, in the order of their lines.
    private(set) var models: [EntityModel] = []

    /// What the last line named.
    private var subject = Subject.none

    /// A key's name seen inside a sentence, which choices under it belong to.
    private var mentioned: String?

    /// Reads the lines.
    ///
    /// - Parameters:
    ///   - lines: The lines, without the header.
    ///   - flags: The flags the header names.
    init(lines: [String], flags: [EntityFlag]) {
        self.flags = flags
        var general: [String] = []
        // Some editors put an asterisk before each line of a comment.
        let filled = lines.filter { !$0.allSatisfy(\.isWhitespace) }
        let isStarred = !filled.isEmpty && filled.allSatisfy { $0.drop(while: \.isWhitespace).hasPrefix("*") }
        for line in lines {
            let content = isStarred ? line.drop(while: \.isWhitespace).drop { $0 == "*" }.dropFirst() : line[...]
            if !read(content) { general.append(String(content.trimmingSuffix(while: \.isWhitespace))) }
        }
        help = Self.joined(general)
        for index in keys.indices { keys[index].kind = Self.kind(of: keys[index]) }
    }

    /// Joins the general lines without empty ones at either end or next to each other.
    ///
    /// - Parameter lines: The lines.
    /// - Returns: The text.
    private static func joined(_ lines: [String]) -> String {
        let kept = lines.indices.filter { !lines[$0].isEmpty || ($0 > 0 && !lines[$0 - 1].isEmpty) }.map { lines[$0] }
        return String(
            kept.joined(separator: "\n").drop(while: \.isWhitespace).trimmingSuffix(while: \.isWhitespace))
    }

    /// Reads one line.
    ///
    /// - Parameter line: The line.
    /// - Returns: `false` if it is general text.
    private mutating func read(_ line: Substring) -> Bool {
        let text = line.drop(while: \.isWhitespace).trimmingSuffix(while: \.isWhitespace)
        if text.isEmpty {
            subject = .none
            return false
        }
        // A heading such as "-------- KEYS --------".
        if text.hasPrefix("---") { return true }
        if EntityModel.isLine(text) {
            guard let model = EntityModel(line: text) else { return false }
            models.append(model)
            return true
        }
        if readChoice(text) || readFlag(text) || readKey(text) { return true }
        if line.first?.isWhitespace == true, goOn(with: text) { return true }
        subject = .none
        mentioned =
            text.matches(of: /"(\w+)"/).last.map { String($0.1) }
            ?? text.wholeMatch(of: /[a-z_]+:?/).map { String($0.0.prefix { $0 != ":" }) }
        return false
    }

    /// Adds a line to what the line above it named.
    ///
    /// - Parameter text: The line, without the space around it.
    /// - Returns: `false` if the line above named nothing.
    private mutating func goOn(with text: Substring) -> Bool {
        switch subject {
        case .none: return false
        case .key(let index): keys[index].help += keys[index].help.isEmpty ? String(text) : " \(text)"
        case .flag(let index): flags[index].help += flags[index].help.isEmpty ? String(text) : " \(text)"
        }
        return true
    }

    /// Reads a line such as `1) stone`.
    ///
    /// - Parameter text: The line, without the space around it.
    /// - Returns: `false` if it isn't one, or if no key was named before it.
    private mutating func readChoice(_ text: Substring) -> Bool {
        guard let match = text.wholeMatch(of: /"?(-?\d+)"?\s*[)=:.-]\s*(\S.*)/) else { return false }
        if case .key(let index) = subject {
            keys[index].choices.append(EntityKey.Choice(value: String(match.1), title: String(match.2)))
            return true
        }
        guard let name = mentioned else { return false }
        mentioned = nil
        add(key: name, help: "")
        return readChoice(text)
    }

    /// Reads a line that begins with the name of one of the header's flags.
    ///
    /// - Parameter text: The line, without the space around it.
    /// - Returns: `false` if it doesn't.
    private mutating func readFlag(_ text: Substring) -> Bool {
        let name = text.prefix { !$0.isWhitespace && $0 != ":" && $0 != "=" }.filter { $0 != "\"" }
        guard let index = flags.firstIndex(where: { $0.name.matchesIgnoringCase(name) }) else { return false }
        // A sentence can begin with a flag's name, but then the name isn't spelt as the header spells it.
        guard flags[index].name == name || text.contains(where: { $0 == ":" || $0 == "=" }) else { return false }
        let rest = text.drop { !$0.isWhitespace && $0 != ":" && $0 != "=" }
        flags[index].help = String(rest.trimmingPrefix(/[\s:=]*(-\s+)?/))
        subject = .flag(index)
        return true
    }

    /// Reads a line that names a key.
    ///
    /// - Parameter text: The line, without the space around it.
    /// - Returns: `false` if it doesn't.
    private mutating func readKey(_ text: Substring) -> Bool {
        let quoted = /"([\w#.]+)"\s*(?:[:=]|-\s)?\s*(.*)/
        let bare = /([a-z_][a-z0-9_]*)\s*=\s*(\S.*)/
        guard let match = text.wholeMatch(of: quoted) ?? text.wholeMatch(of: bare) else { return false }
        add(key: String(match.1), help: String(match.2))
        return true
    }

    /// Adds a key, or adds to it if it is there.
    ///
    /// - Parameters:
    ///   - name: The key.
    ///   - help: What the line says about it.
    private mutating func add(key name: String, help: String) {
        if let index = keys.firstIndex(where: { $0.name == name }) {
            subject = .key(index)
            _ = help.isEmpty || goOn(with: help[...])
            return
        }
        subject = .key(keys.count)
        let standard =
            help.firstMatch(of: /(-?[\d.]*\d) (?:is )?default/)?.1
            ?? help.firstMatch(of: /default(?:s|\s|=|:|is|to|of|value)*(-?[\d.]*\d)/)?.1 ?? ""
        keys.append(EntityKey(name: name, title: name, help: help, kind: .text, standard: String(standard)))
    }

    /// Returns what a key's value is, as far as its name and description tell.
    ///
    /// - Parameter key: The key.
    /// - Returns: The kind.
    private static func kind(of key: EntityKey) -> EntityKey.Kind {
        if !key.choices.isEmpty { return .choices }
        switch key.name {
        case "target", "killtarget", "pathtarget", "deathtarget", "combattarget": return .target
        case "targetname": return .targetName
        case "color", "_color": return .color
        case "model", "model2": return .model
        case "noise", "music": return .sound
        default: return key.standard.isEmpty ? .text : .decimal
        }
    }
}

extension Substring {
    /// Returns the text without the characters at its end that meet a condition.
    ///
    /// - Parameter condition: Returns `true` for a character to drop.
    /// - Returns: The rest.
    fileprivate func trimmingSuffix(while condition: (Character) -> Bool) -> Substring {
        guard let last = lastIndex(where: { !condition($0) }) else { return self[endIndex...] }
        return self[...last]
    }
}
