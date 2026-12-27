// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// Something in a map that the game or its compiler will not do as the mapper expects.
///
/// ``IssueChecker`` finds them, and ``EditorTools/fix(_:)`` repairs those that have a ``Kind/fixTitle``.
///
/// ```swift
/// for issue in issues { print(issue.kind.title, issue.text) }
/// ```
public struct MapIssue: Identifiable, Hashable, Sendable {
    /// What is wrong, the worst first.
    public enum Kind: Int, CaseIterable, Comparable, Hashable, Sendable {
        /// The map isn't closed.
        case leak

        /// A brush whose walls enclose nothing, or a curve with a number of points that the compilers don't read.
        case unbuildable

        /// A map in which no player can start.
        case noStart

        /// An entity of a class that the game doesn't have.
        case unknownClass

        /// An entity without a key or a brush that it can't do without.
        case missingPart

        /// An entity that acts on one that isn't there.
        case missingTarget

        /// An entity that starts a script at a label that isn't there.
        case missingLabel

        /// Something in a script that the game can't do.
        case scriptProblem

        /// A model that the game doesn't have, or can't read.
        case missingModel

        /// A texture that the game doesn't have.
        case missingTexture

        /// Something wrong in the shader of a texture that the map uses.
        case shaderProblem

        /// A brush with walls that the compiler puts somewhere else.
        case movedWall

        /// A texture that slid along its wall, as the map's format can't hold it in place.
        case slidTexture

        /// A brush or a curve that is there twice.
        case duplicate

        /// A group with nothing in it.
        case emptyGroup

        /// Returns `true` if the first kind is worse than the second; otherwise, `false`.
        ///
        /// - Parameters:
        ///   - first: A kind.
        ///   - second: Another.
        /// - Returns: `true` if the first comes first in the list.
        public static func < (first: Kind, second: Kind) -> Bool { first.rawValue < second.rawValue }

        /// What the list calls all issues of the kind.
        public var title: String {
            switch self {
            case .leak: "Leak"
            case .unbuildable: "Brushes and Patches That Can’t Be Built"
            case .noStart: "No Player Start"
            case .unknownClass: "Unknown Entities"
            case .missingPart: "Incomplete Entities"
            case .missingTarget: "Missing Targets"
            case .missingLabel: "Missing Script Labels"
            case .scriptProblem: "Script Problems"
            case .missingModel: "Missing Models"
            case .missingTexture: "Missing Textures"
            case .shaderProblem: "Shader Problems"
            case .movedWall: "Walls the Compiler Moves"
            case .slidTexture: "Textures That Slid"
            case .duplicate: "Duplicate Brushes and Patches"
            case .emptyGroup: "Empty Groups"
            }
        }

        /// What the kind means, and what a fix does.
        public var help: String {
            switch self {
            case .leak:
                "The map isn’t closed, so it can’t be compiled. The red line leads from the entity to the hole."
            case .unbuildable:
                "A brush whose walls enclose nothing is left out, and a patch needs an odd number of points along each side, from 3 to 31. A fix deletes it."
            case .noStart: "The game has no place to put the player."
            case .unknownClass: "The game has no such class, and leaves the entity out."
            case .missingPart: "The entity can’t work without this."
            case .missingTarget: "Nothing in the map has the name that the key gives. A fix removes the key."
            case .missingLabel: "The entity starts a script at a place that isn’t there, so nothing happens."
            case .scriptProblem: "The game can’t do what the script says, or stops there."
            case .missingModel: "The game has no such model, or can’t read it."
            case .missingTexture: "The game has no such texture."
            case .shaderProblem: "The game doesn’t know a word of the shader, or lacks a picture that it names."
            case .movedWall:
                "The compiler straightens walls that are almost straight, or drops fractions. A fix puts them where it leaves them."
            case .slidTexture:
                "The map’s format can’t hold a texture in place on such a wall. A fix aligns it with the wall’s corner."
            case .duplicate:
                "The same brush or patch is there twice, and flickers. A fix deletes the second, unless only one of them is detail or they differ in another setting."
            case .emptyGroup: "Nothing is in the group. A fix removes it."
            }
        }

        /// The title of the button that repairs an issue, or `nil` when only the mapper can.
        public var fixTitle: String? {
            switch self {
            case .unbuildable, .duplicate: "Delete"
            case .movedWall: "Move"
            case .slidTexture: "Align"
            case .missingTarget: "Remove Key"
            case .emptyGroup: "Remove"
            case .leak, .noStart, .unknownClass, .missingPart, .missingLabel, .scriptProblem, .missingModel,
                .missingTexture,
                .shaderProblem:
                nil
            }
        }
    }

    /// What tells an issue from the others, and stays the same as long as it is there.
    public struct ID: Hashable, Sendable {
        /// What is wrong.
        let kind: Kind

        /// The object, or `nil` for something that several share.
        let object: MapDocument.ObjectID?

        /// The wall, the key or the name.
        let part: String
    }

    /// What tells it from the others.
    public let id: ID

    /// What is wrong.
    public var kind: Kind { id.kind }

    /// The objects it is about, in the map's order, which can be none.
    public let objects: [MapDocument.ObjectID]

    /// Whether ``EditorTools/fix(_:)`` can repair it.
    public let hasFix: Bool

    /// The position of the wall in its brush, or `nil` when it isn't about one wall.
    public let face: Int?

    /// What exactly is wrong, in a few words.
    public let text: String

    /// Creates an issue of one object.
    ///
    /// - Parameters:
    ///   - kind: What is wrong.
    ///   - object: The object, or `nil` for the whole map.
    ///   - part: The key, when the object can have several issues of the kind.
    ///   - face: The wall's position in its brush.
    ///   - needsMapper: Whether only the mapper can repair it, although others of the kind have a fix.
    ///   - text: What exactly is wrong.
    init(
        _ kind: Kind, of object: MapDocument.ObjectID?, part: String = "", face: Int? = nil, needsMapper: Bool = false,
        text: String
    ) {
        hasFix = kind.fixTitle != nil && !needsMapper
        id = ID(kind: kind, object: object, part: face.map(String.init) ?? part)
        objects = object.map { [$0] } ?? []
        self.face = face
        self.text = text
    }

    /// Creates an issue that several objects share.
    ///
    /// - Parameters:
    ///   - kind: What is wrong.
    ///   - name: The name they share, in small letters.
    ///   - objects: The objects.
    ///   - text: What exactly is wrong.
    init(_ kind: Kind, named name: String, objects: [MapDocument.ObjectID], text: String) {
        id = ID(kind: kind, object: nil, part: name)
        hasFix = kind.fixTitle != nil
        self.objects = objects
        face = nil
        self.text = text
    }
}
