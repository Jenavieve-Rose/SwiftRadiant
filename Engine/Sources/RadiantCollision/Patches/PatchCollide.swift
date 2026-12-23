// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantFoundation

// Follows: engine/qcommon/cm_patch.c:CM_GeneratePatchCollide

/// A flat piece of a curved surface: the part of a plane that its borders enclose (`facet_t`, `cm_patch.h`).
///
/// ```swift
/// let plane = collide.planes[facet.surfacePlane]
/// for border in collide.borders[facet.borders] { … }
/// ```
public struct PatchFacet: Equatable, Sendable {
    /// The index in ``PatchCollide/planes`` of the plane the facet lies in (`surfacePlane`).
    public let surfacePlane: Int

    /// The facet's borders in ``PatchCollide/borders``, in the reference's order; the count is `numBorders`.
    public let borders: Range<Int>
}

/// One plane that bounds a facet (`borderPlanes`, `borderInward` and `borderNoAdjust` of `facet_t`).
public struct PatchBorder: Equatable, Sendable {
    /// The index in ``PatchCollide/planes`` of the plane (`borderPlanes[k]`).
    public let plane: Int

    /// A Boolean value that indicates whether the plane is used as it is rather than turned round
    /// (`borderInward[k]`).
    public let isInward: Bool

    /// A Boolean value that indicates whether a trace must not push the plane out by the box's size
    /// (`borderNoAdjust[k]`).
    public let noAdjust: Bool
}

/// What a trace collides with where a map has a curved surface (`patchCollide_t`, `cm_patch.c`).
///
/// The curve is subdivided into flat facets, each bounded by planes at its edges and by bevels that stop a
/// box from poking past a sharp edge. Planes, facets and borders are flat arrays in the reference's order, so
/// the trace code reads them without indirection.
///
/// ```swift
/// let collide = try PatchCollide(width: 3, height: 3, points: controlPoints, subdivisions: 16)
/// ```
public struct PatchCollide: Equatable, Sendable {
    /// The most facets one patch can have (`MAX_FACETS`, `cm_patch.h`).
    public static let maximumFacetCount = 1024

    /// The most planes one patch can have (`MAX_PATCH_PLANES`, `cm_patch.h`).
    public static let maximumPlaneCount = PatchPlaneTable.maximumCount

    /// The most borders one facet can have (`4 + 6 + 16`, the size of `borderPlanes`).
    public static let maximumBorderCount = 26

    /// The box round the subdivided points, one unit larger on every side (`bounds`).
    public let bounds: Bounds

    /// The surface and border planes, each once, with their sign bits (`planes` and `numPlanes`).
    public let planes: [Plane]

    /// The facets (`facets` and `numFacets`).
    public let facets: [PatchFacet]

    /// The borders of every facet, one facet after another.
    public let borders: [PatchBorder]

    /// Works out the collision of a patch (`CM_GeneratePatchCollide`, `cm_patch.c`).
    ///
    /// - Parameters:
    ///   - width: The control points in a row, odd and from 3 to 129.
    ///   - height: The rows, odd and from 3 to 129.
    ///   - points: The control points, row after row.
    ///   - subdivisions: How far, in world units, the curve may stray from the facets; `CMod_LoadPatches`
    ///     passes the shader's value, at least `MIN_MAP_SUBDIVISIONS`.
    /// - Throws: `EngineError.drop(_:)` with the reference's message when the size isn't a patch's, or when the
    ///   patch needs more planes, facets or winding points than the reference allows.
    public init(width: Int, height: Int, points: [Vector3], subdivisions: Float) throws(EngineError) {
        var grid = try CollisionGrid(width: width, height: height, points: points)
        grid.subdivide(subdivisions: subdivisions)
        // the box is taken before the facets and grown by one unit for epsilon purposes after them
        let box = grid.bounds
        var builder = PatchCollideBuilder(grid: grid)
        try builder.build()
        bounds = Bounds(
            minimum: Vector3(box.minimum.x - 1, box.minimum.y - 1, box.minimum.z - 1),
            maximum: Vector3(box.maximum.x + 1, box.maximum.y + 1, box.maximum.z + 1))
        planes = builder.table.planes
        facets = builder.facets
        borders = builder.borders
    }
}
