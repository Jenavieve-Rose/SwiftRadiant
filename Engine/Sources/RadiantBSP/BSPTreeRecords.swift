// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `BspLeaf`, `BspNode`, `BspBrushSide`, `BspBrush`, `BspFog` and `BspModel` in the reference's
// `engine/formats/include/fakk/bsp.h`
public import RadiantFoundation

/// A leaf of the tree (`dleaf_t`).
public struct BSPLeaf: Equatable, Sendable {
    /// The visibility cluster, or -1 for none.
    public var cluster: Int
    /// The area, or -1 for none.
    public var area: Int
    /// The corner with the least coordinates.
    public var mins: SIMD3<Int32>
    /// The corner with the most coordinates.
    public var maxs: SIMD3<Int32>
    /// The first of its entries in the leaf surfaces.
    public var firstLeafSurface: Int
    /// How many leaf surfaces it has.
    public var leafSurfaceCount: Int
    /// The first of its entries in the leaf brushes.
    public var firstLeafBrush: Int
    /// How many leaf brushes it has.
    public var leafBrushCount: Int

    /// Creates a leaf.
    ///
    /// - Parameters:
    ///   - cluster: The visibility cluster, or -1 for none.
    ///   - area: The area, or -1 for none.
    ///   - mins: The corner with the least coordinates.
    ///   - maxs: The corner with the most coordinates.
    ///   - firstLeafSurface: The first of its entries in the leaf surfaces.
    ///   - leafSurfaceCount: How many leaf surfaces it has.
    ///   - firstLeafBrush: The first of its entries in the leaf brushes.
    ///   - leafBrushCount: How many leaf brushes it has.
    public init(
        cluster: Int,
        area: Int,
        mins: SIMD3<Int32>,
        maxs: SIMD3<Int32>,
        firstLeafSurface: Int,
        leafSurfaceCount: Int,
        firstLeafBrush: Int,
        leafBrushCount: Int
    ) {
        self.cluster = cluster
        self.area = area
        self.mins = mins
        self.maxs = maxs
        self.firstLeafSurface = firstLeafSurface
        self.leafSurfaceCount = leafSurfaceCount
        self.firstLeafBrush = firstLeafBrush
        self.leafBrushCount = leafBrushCount
    }
}

/// A node of the tree (`dnode_t`).
public struct BSPNode: Equatable, Sendable {
    /// The splitting plane.
    public var plane: Int
    /// The front child and back child; a negative number `n` is the leaf `-(n + 1)`.
    public var children: SIMD2<Int32>
    /// The corner with the least coordinates.
    public var mins: SIMD3<Int32>
    /// The corner with the most coordinates.
    public var maxs: SIMD3<Int32>

    /// Creates a node.
    ///
    /// - Parameters:
    ///   - plane: The splitting plane.
    ///   - children: The front child and back child; a negative number `n` is the leaf `-(n + 1)`.
    ///   - mins: The corner with the least coordinates.
    ///   - maxs: The corner with the most coordinates.
    public init(
        plane: Int,
        children: SIMD2<Int32>,
        mins: SIMD3<Int32>,
        maxs: SIMD3<Int32>
    ) {
        self.plane = plane
        self.children = children
        self.mins = mins
        self.maxs = maxs
    }
}

/// A side of a brush (`dbrushside_t`).
public struct BSPBrushSide: Equatable, Sendable {
    /// The side's plane.
    public var plane: Int
    /// The side's shader.
    public var shader: Int

    /// Creates a brush side.
    ///
    /// - Parameters:
    ///   - plane: The side's plane.
    ///   - shader: The side's shader.
    public init(
        plane: Int,
        shader: Int
    ) {
        self.plane = plane
        self.shader = shader
    }
}

/// A convex solid (`dbrush_t`).
public struct BSPBrush: Equatable, Sendable {
    /// The first of its sides.
    public var firstSide: Int
    /// How many sides it has.
    public var sideCount: Int
    /// The shader that gives its contents.
    public var shader: Int

    /// Creates a brush.
    ///
    /// - Parameters:
    ///   - firstSide: The first of its sides.
    ///   - sideCount: How many sides it has.
    ///   - shader: The shader that gives its contents.
    public init(
        firstSide: Int,
        sideCount: Int,
        shader: Int
    ) {
        self.firstSide = firstSide
        self.sideCount = sideCount
        self.shader = shader
    }
}

/// A fog volume (`dfog_t`).
public struct BSPFog: Equatable, Sendable {
    /// The fog's shader name.
    public var shader: String
    /// The brush that holds the fog.
    public var brush: Int
    /// The side of that brush where the fog's surface shows, or -1.
    public var visibleSide: Int

    /// Creates a fog.
    ///
    /// - Parameters:
    ///   - shader: The fog's shader name.
    ///   - brush: The brush that holds the fog.
    ///   - visibleSide: The side of that brush where the fog's surface shows, or -1.
    public init(
        shader: String,
        brush: Int,
        visibleSide: Int
    ) {
        self.shader = shader
        self.brush = brush
        self.visibleSide = visibleSide
    }
}

/// A model: the world, or an entity's brushes (`dmodel_t`).
public struct BSPModel: Equatable, Sendable {
    /// The corner with the least coordinates.
    public var mins: Vector3
    /// The corner with the most coordinates.
    public var maxs: Vector3
    /// The first of its surfaces.
    public var firstSurface: Int
    /// How many surfaces it has.
    public var surfaceCount: Int
    /// The first of its brushes.
    public var firstBrush: Int
    /// How many brushes it has.
    public var brushCount: Int

    /// Creates a model.
    ///
    /// - Parameters:
    ///   - mins: The corner with the least coordinates.
    ///   - maxs: The corner with the most coordinates.
    ///   - firstSurface: The first of its surfaces.
    ///   - surfaceCount: How many surfaces it has.
    ///   - firstBrush: The first of its brushes.
    ///   - brushCount: How many brushes it has.
    public init(
        mins: Vector3,
        maxs: Vector3,
        firstSurface: Int,
        surfaceCount: Int,
        firstBrush: Int,
        brushCount: Int
    ) {
        self.mins = mins
        self.maxs = maxs
        self.firstSurface = firstSurface
        self.surfaceCount = surfaceCount
        self.firstBrush = firstBrush
        self.brushCount = brushCount
    }
}
