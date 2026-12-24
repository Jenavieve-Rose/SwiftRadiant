// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: GetToken and ParseBrush, id's qutils/QBSP/MAP.C; GetToken, id's common/scriplib.c; ParseBrush, id's
// bsp/qbsp3/map.c; ParseRawBrush, id's q3map/map.c

/// How a map file says where a texture lies on a face.
public enum MapFormat: String, CaseIterable, Sendable {
    /// id's first format: a shift, a rotation and a scale along the nearest axis.
    ///
    /// Quake II and later games add three numbers for the face's flags. A file of any game may have them.
    case standard

    /// Valve's version 220: two texture axes for each face, with a shift, a rotation and a scale.
    case valve

    /// id's brush primitives: a matrix for each face, in blocks named `brushDef`.
    case brushPrimitives
}

/// What a game's tools accept in a map file, and how they read it.
///
/// ```swift
/// let quake = MapDialect(formats: [.standard, .valve], comments: .slashes, hasWholeShifts: true)
/// ```
public struct MapDialect: Equatable, Sendable {
    /// What starts a comment, besides `//`.
    public enum Comments: Sendable {
        /// Nothing else, as in Quake, where `#` can start a texture's name.
        case slashes

        /// `;`, `#` and `/*` too, as in Quake II and later games. A `;` also ends the word before it.
        case script
    }

    /// The formats the game's maps can use, the one for new maps first.
    public let formats: [MapFormat]

    /// What starts a comment.
    public let comments: Comments

    /// A Boolean value that indicates whether the game's compiler drops the fraction of a standard face's shift.
    public let hasWholeShifts: Bool

    /// A Boolean value that indicates whether the game's compiler drops the fraction of a standard face's rotation.
    public let hasWholeRotation: Bool

    /// A Boolean value that indicates whether every face has flags, so that a new face gets them too.
    public let hasFaceFlags: Bool

    /// A Boolean value that indicates whether the game's compiler turns a face that is almost along an axis onto it
    /// (`SnapPlane`, `q3map/map.c`).
    public let snapsPlanes: Bool

    /// A Boolean value that indicates whether the game's compiler drops the fractions of a face's points, so that a
    /// wall the editor makes or changes needs whole ones.
    public let hasWholePoints: Bool

    /// Creates a dialect.
    ///
    /// - Parameters:
    ///   - formats: The formats, the one for new maps first.
    ///   - comments: What starts a comment.
    ///   - hasWholeShifts: `true` if the compiler drops the fraction of a shift.
    ///   - hasWholeRotation: `true` if the compiler drops the fraction of a rotation.
    ///   - hasFaceFlags: `true` if every face has flags.
    ///   - snapsPlanes: `true` if the compiler turns a face that is almost along an axis onto it.
    ///   - hasWholePoints: `true` if the compiler drops the fractions of a face's points.
    public init(
        formats: [MapFormat], comments: Comments, hasWholeShifts: Bool = false, hasWholeRotation: Bool = false,
        hasFaceFlags: Bool = false, snapsPlanes: Bool = true, hasWholePoints: Bool = false
    ) {
        self.formats = formats
        self.comments = comments
        self.hasWholeShifts = hasWholeShifts
        self.hasWholeRotation = hasWholeRotation
        self.hasFaceFlags = hasFaceFlags
        self.snapsPlanes = snapsPlanes
        self.hasWholePoints = hasWholePoints
    }

    /// The same dialect for a compiler that leaves every face exactly where its points put it.
    public var exact: MapDialect {
        MapDialect(
            formats: formats, comments: comments, hasWholeShifts: hasWholeShifts, hasWholeRotation: hasWholeRotation,
            hasFaceFlags: hasFaceFlags, snapsPlanes: false, hasWholePoints: false)
    }

    /// A dialect that reads every format and changes no number, for looking into a map of an unknown game.
    public static let everything = MapDialect(formats: MapFormat.allCases, comments: .script)
}
