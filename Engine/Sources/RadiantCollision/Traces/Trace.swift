// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: trace_t (the reference's engine/qcommon/q_shared.h); cm_noCurves and cm_playerCurveClip
// (engine/qcommon/cm_load.c, CM_LoadMap)
public import RadiantBSP
public import RadiantFoundation

/// How far a box got on its way through a model, and what stopped it (`trace_t`).
///
/// The fields keep the reference's meaning and values bit for bit, so a result can be compared, saved or sent
/// as the reference's would be. The pointer to the entity hit (`ent`) is the game's business and is not here.
///
/// ```swift
/// let down = try clip.trace(from: feet, to: feet - Vector3(0, 0, 18), mask: [.solid, .playerClip],
///                           context: &context)
/// if down.fraction < 1, down.plane.normal.z > 0.7 { land(on: down.plane) }
/// ```
public struct Trace: Equatable, Sendable {
    /// A Boolean value that indicates whether the whole way is inside something solid; ``plane`` is then not
    /// valid (`allsolid`).
    public var allSolid = false
    /// A Boolean value that indicates whether the start is inside something solid (`startsolid`).
    public var startSolid = false
    /// The part of the way that is free, from 0 to 1; 1 means nothing was hit (`fraction`).
    public var fraction: Float = 1
    /// Where the box ends up (`endpos`).
    public var endPosition: Vector3 = .zero
    /// The plane that was hit, valid when ``fraction`` is below 1 and ``allSolid`` is not set (`plane`).
    ///
    /// A brush hit copies the whole plane; a curve hit sets only its normal and distance and leaves the type and
    /// sign bits as they were, as the reference does.
    public var plane = ClipPlane(normal: .zero, distance: 0, type: 0, signBits: 0)
    /// What the surface that was hit is like (`surfaceFlags`).
    public var surfaceFlags: SurfaceFlags = []
    /// What fills the solid that was hit, or the one the start is in (`contents`).
    public var contents: ContentFlags = []
    /// The entity the surface belongs to (`entityNum`); collision leaves it 0 and the game fills it in.
    public var entityNumber = 0

    /// Creates the result of a trace that nothing has stopped yet: fraction 1, everything else zero, as the
    /// reference's `Com_Memset` leaves it.
    public init() {}
}

/// Which curved surfaces stop traces: the reference's `cm_noCurves` and `cm_playerCurveClip` settings.
///
/// ```swift
/// context.curves = TraceCurves(collide: noCurves == 0, clipPoints: playerCurveClip != 0)
/// ```
public struct TraceCurves: Equatable, Sendable {
    /// A Boolean value that indicates whether curves stop traces at all (`cm_noCurves 0`).
    public var collide: Bool
    /// A Boolean value that indicates whether curves stop traces of a point too (`cm_playerCurveClip 1`).
    public var clipPoints: Bool

    /// The reference's defaults: `cm_noCurves 0`, `cm_playerCurveClip 1`.
    public static let standard = TraceCurves(collide: true, clipPoints: true)

    /// Creates the settings.
    ///
    /// - Parameters:
    ///   - collide: Whether curves stop traces at all.
    ///   - clipPoints: Whether curves stop traces of a point.
    public init(collide: Bool, clipPoints: Bool) {
        self.collide = collide
        self.clipPoints = clipPoints
    }
}
