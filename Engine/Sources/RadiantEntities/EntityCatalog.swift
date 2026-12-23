// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

/// Something in a file of descriptions that couldn't be read.
///
/// ```swift
/// for problem in catalog.problems { print(problem) }  // entities.def:12: no colour
/// ```
public struct EntityProblem: Error, Equatable, Sendable, CustomStringConvertible {
    /// The file's path.
    public let file: String

    /// The line, counted from 1.
    public let line: Int

    /// What is wrong, in a few words.
    public let message: String

    /// Creates a problem.
    ///
    /// - Parameters:
    ///   - file: The file's path.
    ///   - line: The line, counted from 1.
    ///   - message: What is wrong, in a few words.
    public init(file: String, line: Int, message: String) {
        self.file = file
        self.line = line
        self.message = message
    }

    /// The file, line and message on one line.
    public var description: String { "\(file):\(line): \(message)" }
}

/// What a reader found in one file.
///
/// ```swift
/// let file = QuakedReader.read(bytes, file: "entities.def")
/// ```
public struct EntityFile: Equatable, Sendable {
    /// The classes, in the file's order.
    public var classes: [EntityClass] = []

    /// What couldn't be read.
    ///
    /// The classes around it were.
    public var problems: [EntityProblem] = []

    /// Creates what a reader found.
    ///
    /// - Parameters:
    ///   - classes: The classes, in the file's order.
    ///   - problems: What couldn't be read.
    public init(classes: [EntityClass] = [], problems: [EntityProblem] = []) {
        self.classes = classes
        self.problems = problems
    }
}

/// Every kind of entity that an open game describes.
///
/// ```swift
/// let catalog = EntityCatalog([ourDefinitions, tikiDescriptions])
/// let door = catalog["func_door"]
/// ```
public struct EntityCatalog: Equatable, Sendable {
    /// The classes, in the order of their names without regard to case.
    public let classes: [EntityClass]

    /// What couldn't be read in any of the files.
    public let problems: [EntityProblem]

    /// The position in ``classes`` of each name in lower case.
    private let positions: [String: Int]

    /// Joins what several files describe.
    ///
    /// - Parameter files: The files. Where two describe a class of one name, in any case, the first one's counts.
    public init(_ files: [EntityFile]) {
        var known: Set<String> = []
        classes = files.flatMap(\.classes).filter { known.insert($0.name.lowercasedASCII).inserted }
            .map { ($0.name.lowercasedASCII, $0) }.sorted { $0.0 < $1.0 }.map(\.1)
        problems = files.flatMap(\.problems)
        positions = Dictionary(
            uniqueKeysWithValues: classes.enumerated().map { ($1.name.lowercasedASCII, $0) })
    }

    /// The class for a model that is only there to be seen, or `nil` when the game's maps can't name one.
    public var modelClass: EntityClass? {
        classes.first { kind in
            guard case .point = kind.shape, kind.name.lowercasedASCII.hasSuffix("_model") else { return false }
            return kind.keys.contains { $0.name == "model" }
        }
    }

    /// Accesses the class of a name.
    ///
    /// - Parameter name: The name, in any case.
    /// - Returns: The class, or `nil` when no file describes it.
    public subscript(name: String) -> EntityClass? { positions[name.lowercasedASCII].map { classes[$0] } }
}
