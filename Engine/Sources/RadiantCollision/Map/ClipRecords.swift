// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: cplane_t and PlaneTypeForNormal (the reference's engine/qcommon/q_shared.h); cNode_t, cLeaf_t,
// cshader_t, cbrushside_t, cbrush_t and cmodel_t (engine/qcommon/cm_local.h)
public import RadiantBSP
public import RadiantFoundation

/// A plane of the tree or of a brush, ready for fast side tests (`cplane_t`).
///
/// ``type`` keeps the reference's numbers, because the queries test `type < 3`: 0, 1 and 2 are the positive
/// axes, 3 any other direction (negative axes included), 4 a zero normal, and the box hull's negative planes
/// are 3, 4 and 5 (`CM_InitBoxHull`).
public struct ClipPlane: Equatable, Sendable {
    /// The front's direction.
    public var normal: Vector3
    /// The distance from the origin along ``normal``.
    public var distance: Float
    /// The axis of an axial plane (0, 1 or 2), or 3 and above for any other (`type`).
    public var type: UInt8
    /// Bit 0 set when the normal's x is negative, bit 1 for y, bit 2 for z (`signbits`).
    public var signBits: UInt8

    /// Creates a plane, working out its type and sign bits as `CMod_LoadPlanes` does.
    ///
    /// - Parameters:
    ///   - normal: The front's direction.
    ///   - distance: The distance from the origin along the normal.
    public init(normal: Vector3, distance: Float) {
        self.normal = normal
        self.distance = distance
        type = Self.type(of: normal)
        signBits = (normal.x < 0 ? 1 : 0) | (normal.y < 0 ? 2 : 0) | (normal.z < 0 ? 4 : 0)
    }

    /// Creates a plane with a given type and sign bits.
    ///
    /// - Parameters:
    ///   - normal: The front's direction.
    ///   - distance: The distance from the origin along the normal.
    ///   - type: The reference's plane type.
    ///   - signBits: The signs of the normal's components.
    public init(normal: Vector3, distance: Float, type: UInt8, signBits: UInt8) {
        self.normal = normal
        self.distance = distance
        self.type = type
        self.signBits = signBits
    }

    /// A Boolean value that indicates whether the normal is a positive axis (`type < 3`).
    public var isAxial: Bool { type < 3 }

    /// Returns a normal's plane type (`PlaneTypeForNormal`, `q_shared.h`).
    ///
    /// - Parameter normal: The normal.
    /// - Returns: 0, 1 or 2 for a positive axis, 4 for a zero normal, 3 for any other.
    static func type(of normal: Vector3) -> UInt8 {
        if normal.x == 1 { return 0 }
        if normal.y == 1 { return 1 }
        if normal.z == 1 { return 2 }
        if normal.x == 0, normal.y == 0, normal.z == 0 { return 4 }
        return 3
    }
}

/// A node of the tree (`cNode_t`).
public struct ClipNode: Equatable, Sendable {
    /// The splitting plane, an index into ``ClipMap/planes``.
    public var plane: Int
    /// The child in front of the plane: a node, or the leaf `-(front + 1)` when negative (`children[0]`).
    public var front: Int
    /// The child behind the plane, numbered as ``front`` (`children[1]`).
    public var back: Int
}

/// A leaf of the tree, or the leaf that holds a model's brushes and surfaces (`cLeaf_t`).
///
/// Its brushes are ``ClipMap/leafBrushes`` from ``firstLeafBrush``, and its surfaces are
/// ``ClipMap/leafSurfaces`` from ``firstLeafSurface``; a surface is a patch when
/// ``ClipMap/surfacePatches`` gives it one.
public struct ClipLeaf: Equatable, Sendable {
    /// The visibility cluster, or -1 for none.
    public var cluster: Int
    /// The area, or -1 for none.
    public var area: Int
    /// The first of its entries in ``ClipMap/leafBrushes``; -1 for a model without brushes.
    public var firstLeafBrush: Int
    /// How many leaf brushes it has.
    public var leafBrushCount: Int
    /// The first of its entries in ``ClipMap/leafSurfaces``.
    public var firstLeafSurface: Int
    /// How many leaf surfaces it has.
    ///
    /// The reference sets a model without surfaces to -1 (`CMod_LoadSubmodels`), which its loops read as none;
    /// here it is 0.
    public var leafSurfaceCount: Int

    /// The leaf's entries in ``ClipMap/leafBrushes``.
    public var leafBrushRange: Range<Int> {
        leafBrushCount > 0 ? firstLeafBrush..<(firstLeafBrush + leafBrushCount) : 0..<0
    }

    /// The leaf's entries in ``ClipMap/leafSurfaces``.
    public var leafSurfaceRange: Range<Int> {
        leafSurfaceCount > 0 ? firstLeafSurface..<(firstLeafSurface + leafSurfaceCount) : 0..<0
    }

    /// A leaf with no cluster, area, brushes or surfaces of its own: cluster 0 and area 0, as the reference's
    /// zeroed memory leaves a model's leaf.
    static let zero = ClipLeaf(
        cluster: 0, area: 0, firstLeafBrush: 0, leafBrushCount: 0, firstLeafSurface: 0, leafSurfaceCount: 0)
}

/// A material as collision sees it (`cshader_t`).
public struct ClipShader: Equatable, Sendable {
    /// The material's name.
    public var name: String
    /// What its surfaces are like.
    public var surfaceFlags: SurfaceFlags
    /// What its volumes are made of.
    public var contentFlags: ContentFlags
    /// How finely its curves are divided, as the map stores it.
    public var subdivisions: Int
}

/// A side of a brush (`cbrushside_t`).
public struct ClipBrushSide: Equatable, Sendable {
    /// The side's plane, an index into ``ClipMap/planes``.
    public var plane: Int
    /// The side's shader.
    public var shader: Int
    /// The shader's surface flags, which a trace that hits the side reports.
    public var surfaceFlags: SurfaceFlags
}

/// A convex solid (`cbrush_t`).
///
/// The per-query `checkcount` of the C is not here: the map is shared, so a query keeps its own marks in a
/// ``ClipVisitMarks``.
public struct ClipBrush: Equatable, Sendable {
    /// The shader that gave the contents.
    public var shader: Int
    /// What the solid is made of.
    public var contents: ContentFlags
    /// The least corner, from the first, third and fifth sides (`CM_BoundBrush`).
    public var mins: Vector3
    /// The greatest corner, from the second, fourth and sixth sides.
    public var maxs: Vector3
    /// The first of its sides in ``ClipMap/brushSides``.
    public var firstSide: Int
    /// How many sides it has, at least 6.
    public var sideCount: Int

    /// The brush's entries in ``ClipMap/brushSides``.
    public var sideRange: Range<Int> { firstSide..<(firstSide + sideCount) }
}

/// A model: the world, or an entity's brushes and surfaces (`cmodel_t`).
public struct ClipModel: Equatable, Sendable {
    /// The least corner, the map's spread by one unit.
    public var mins: Vector3
    /// The greatest corner, the map's spread by one unit.
    public var maxs: Vector3
    /// The leaf that lists a submodel's brushes and surfaces; the world's is empty, because it uses the tree.
    public var leaf: ClipLeaf
}

/// The collision inputs of one curved surface, as `CMod_LoadPatches` gathers them.
///
/// The colliders themselves (`CM_GeneratePatchCollide`, `cm_patch.c`) are made from these, in the same order,
/// into ``ClipMap/patchCollides``.
public struct ClipPatchSource: Equatable, Sendable {
    /// The surface's index in the map.
    public var surface: Int
    /// The surface's shader.
    public var shader: Int
    /// The shader's contents, which make the patch collide.
    public var contents: ContentFlags
    /// The shader's surface flags.
    public var surfaceFlags: SurfaceFlags
    /// The control points across.
    public var width: Int
    /// The control points down.
    public var height: Int
    /// The shader's subdivisions, raised to at least 16 (`MIN_MAP_SUBDIVISIONS`); the C passes it to
    /// `CM_GeneratePatchCollide` as a `float`.
    public var subdivisions: Int
    /// The control points' positions, `width` by `height`, rows of `width`.
    public var points: [Vector3]
}
