// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Valve's public description of the FGD format
import RadiantFoundation

/// The reader of `.fgd` files, in which many mods describe their entities.
///
/// Valve's Worldcraft introduced them. A class can take keys, flags, a box and a colour from base classes anywhere
/// in the file. Statements this doesn't know, such as `@mapversion`, are passed over. After a mistake, reading goes on
/// at the next `@`.
///
/// ```swift
/// let file = FGDReader.read(bytes, file: "quake.fgd")
/// ```
public enum FGDReader {
    /// Reads every class in a file.
    ///
    /// - Parameters:
    ///   - contents: The file.
    ///   - file: The file's path, for the classes and the problems.
    /// - Returns: The classes that can be placed, and what couldn't be read.
    public static func read(_ contents: [UInt8], file: String) -> EntityFile {
        var parser = FGDParser(tokens: FGDToken.tokens(of: contents), file: file)
        parser.run()
        return parser.result
    }
}

/// The state of reading one `.fgd` file.
struct FGDParser {
    /// The file's words that are left to read, and the current place in them.
    private var cursor: FGDCursor

    /// A class as the file has it, without what its base classes add.
    private struct Statement {
        /// The class.
        var entity: EntityClass

        /// Whether it is only a base for others.
        let isBase: Bool

        /// Whether it gives its own box.
        var hasBox = false

        /// The names of its base classes.
        var bases: [String] = []
    }

    /// The classes, in the file's order.
    private var statements: [Statement] = []

    /// The base classes, by name in lower case.
    private var bases: [String: Statement] = [:]

    /// What was read so far.
    private(set) var result = EntityFile()

    /// Prepares to read.
    ///
    /// - Parameters:
    ///   - tokens: The file's words.
    ///   - file: The file's path.
    init(tokens: [FGDToken], file: String) { cursor = FGDCursor(tokens: tokens, file: file) }

    /// Reads the whole file.
    mutating func run() {
        while cursor.skipToStatement() {
            do { try readStatement() } catch { result.problems.append(error) }
        }
        // Only now is every base class known: some files have them at the end.
        for statement in statements where statement.isBase { bases[statement.entity.name.lowercasedASCII] = statement }
        for statement in statements where !statement.isBase {
            result.classes.append(joined(statement, inside: []).entity)
        }
        result.problems.sort { $0.line < $1.line }
    }

    /// Gives a class what its base classes have and it hasn't.
    ///
    /// Of two that give the same key, the last one counts.
    ///
    /// - Parameters:
    ///   - statement: The class.
    ///   - names: The names of the base classes this one is being read for, so that a circle of them ends.
    /// - Returns: The class with the keys of its base classes before its own.
    private mutating func joined(_ statement: Statement, inside names: Set<String>) -> Statement {
        var inherited: [Statement] = []
        for name in statement.bases where !names.contains(name.lowercasedASCII) {
            if let base = bases[name.lowercasedASCII] {
                inherited.append(joined(base, inside: names.union([name.lowercasedASCII])))
            } else {
                let line = statement.entity.line
                let problem = EntityProblem(file: cursor.file, line: line, message: "no base class \(name)")
                if !result.problems.contains(problem) { result.problems.append(problem) }
            }
        }
        var statement = statement
        for base in inherited.reversed() { Self.add(base, to: &statement) }
        return statement
    }

    /// Reads one statement, whose `@` is next.
    ///
    /// - Throws: ``EntityProblem`` at the first word that doesn't fit.
    private mutating func readStatement() throws(EntityProblem) {
        let line = cursor.line
        try cursor.expect("@")
        let keyword = try cursor.word().lowercasedASCII
        guard ["baseclass", "pointclass", "solidclass"].contains(keyword) else { return }
        let isBrush = keyword == "solidclass"
        let box = Bounds(minimum: Vector3(-8, -8, -8), maximum: Vector3(8, 8, 8))
        var statement = Statement(
            entity: EntityClass(
                name: "", shape: isBrush ? .brush : .point(box), help: "", source: cursor.file, line: line),
            isBase: keyword == "baseclass")
        while !cursor.skip("=") { try readProperty(into: &statement) }
        var entity = statement.entity
        entity.name = try cursor.word()
        if cursor.skip(":") { entity.help = try cursor.joinedText() }
        try cursor.expect("[")
        while !cursor.skip("]") { try readKey(into: &entity) }
        entity.flags.sort { $0.bit < $1.bit }
        if isBrush { entity.shape = .brush }
        statement.entity = entity
        statements.append(statement)
    }

    /// Reads something that stands before a class's name, such as `size(-16 -16 -24, 16 16 32)`.
    ///
    /// - Parameter statement: The class, changed.
    /// - Throws: ``EntityProblem`` when its brackets don't match.
    private mutating func readProperty(into statement: inout Statement) throws(EntityProblem) {
        let name = try cursor.word().lowercasedASCII
        guard cursor.isNext("(") else { return }
        let arguments = try cursor.bracketed()
        let numbers = arguments.compactMap { Float($0.text) }
        switch name {
        case "base":
            statement.bases += arguments.map(\.text).filter { $0 != "," }
        case "size" where numbers.count == 6:
            statement.hasBox = true
            statement.entity.shape = .point(
                Bounds(
                    minimum: Vector3(numbers[0], numbers[1], numbers[2]),
                    maximum: Vector3(numbers[3], numbers[4], numbers[5])))
        case "size" where numbers.count == 3:
            let half = Vector3(numbers[0], numbers[1], numbers[2]) * 0.5
            statement.hasBox = true
            statement.entity.shape = .point(Bounds(minimum: half * -1, maximum: half))
        case "color" where numbers.count == 3:
            statement.entity.color = SIMD3(numbers[0], numbers[1], numbers[2]) / 255
        case "model", "studio":
            let path = arguments.first { $0.isText && $0.text.contains("/") }?.text
            // Quake's models can begin with a colon, which tells the editor that the path is a file's.
            if let path { statement.entity.models = [EntityModel(path: String(path.trimmingPrefix(":")))] }
        default: break
        }
    }

    /// Gives a class what a base class has and it hasn't yet.
    ///
    /// - Parameters:
    ///   - base: The base class.
    ///   - statement: The class, changed.
    private static func add(_ base: Statement, to statement: inout Statement) {
        let own = statement.entity
        statement.entity.keys = base.entity.keys.filter { key in !own.keys.contains { $0.name == key.name } } + own.keys
        statement.entity.flags += base.entity.flags.filter { flag in !own.flags.contains { $0.bit == flag.bit } }
        statement.entity.flags.sort { $0.bit < $1.bit }
        statement.entity.color = own.color ?? base.entity.color
        statement.entity.models = own.models.isEmpty ? base.entity.models : own.models
        if !statement.hasBox, base.hasBox, case .point = own.shape {
            statement.entity.shape = base.entity.shape
            statement.hasBox = true
        }
    }

    /// Reads a key or the list of spawn flags.
    ///
    /// - Parameter entity: The class, changed. A key of the same name from a base class is replaced.
    /// - Throws: ``EntityProblem`` at the first word that doesn't fit.
    private mutating func readKey(into entity: inout EntityClass) throws(EntityProblem) {
        let name = try cursor.word()
        try cursor.expect("(")
        let type = try cursor.word().lowercasedASCII
        try cursor.expect(")")
        if cursor.nextWord(is: "readonly") || cursor.nextWord(is: "report") { _ = try cursor.word() }
        var parts: [String] = []
        while cursor.skip(":") { parts.append(cursor.isNext(":") ? "" : try cursor.joinedText()) }
        let rows = cursor.skip("=") ? try readRows() : []
        if type == "flags" {
            let flags = rows.compactMap { row -> EntityFlag? in
                guard let value = UInt32(row[0]), value.nonzeroBitCount == 1 else { return nil }
                return EntityFlag(
                    bit: value.trailingZeroBitCount, name: row.count > 1 ? row[1] : row[0],
                    help: row.count > 3 ? row[3] : "", isOnByDefault: row.count > 2 && row[2] == "1")
            }
            entity.flags.removeAll { old in flags.contains { $0.bit == old.bit } }
            entity.flags += flags
            return
        }
        let choices = rows.map { EntityKey.Choice(value: $0[0], title: $0.count > 1 ? $0[1] : $0[0]) }
        let title = parts.first.flatMap { $0.isEmpty ? nil : $0 } ?? name
        let key = EntityKey(
            name: name, title: title, help: parts.count > 2 ? parts[2] : "", kind: Self.kind(ofType: type),
            standard: parts.count > 1 ? parts[1] : "", choices: choices)
        if let index = entity.keys.firstIndex(where: { $0.name == name }) {
            entity.keys[index] = key
        } else {
            entity.keys.append(key)
        }
    }

    /// Reads the rows of a list of choices or flags, with its brackets.
    ///
    /// - Returns: The parts of each row that colons separate, at least one.
    /// - Throws: ``EntityProblem`` when the list never ends.
    private mutating func readRows() throws(EntityProblem) -> [[String]] {
        try cursor.expect("[")
        var rows: [[String]] = []
        while !cursor.skip("]") {
            var row = [try cursor.word()]
            while cursor.skip(":") { row.append(cursor.isNext(":") ? "" : try cursor.joinedText()) }
            rows.append(row)
        }
        return rows
    }

    /// Returns what a key of one of the format's types holds.
    ///
    /// - Parameter type: The type in lower case.
    /// - Returns: The kind, which is text for a type this doesn't know.
    private static func kind(ofType type: String) -> EntityKey.Kind {
        switch type {
        case "integer": .integer
        case "float": .decimal
        case "choices": .choices
        case "target_destination": .target
        case "target_source": .targetName
        case "color1", "color255": .color
        case "studio": .model
        case "sound": .sound
        default: .text
        }
    }
}
