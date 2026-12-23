// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `BspShader`, `BspPlane`, `BspSurface` and `BspDrawVert` in the reference's
// `engine/formats/include/fakk/bsp.h`
public import RadiantFoundation

/// A material a map's surfaces and brushes name (`dshader_t`).
public struct BSPShader: Equatable, Sendable {
    /// The material's name, such as `textures/city/wall1`.
    public var name: String
    /// What the surface is like to walk on and light.
    public var surfaceFlags: SurfaceFlags
    /// What the volume is made of.
    public var contentFlags: ContentFlags
    /// How finely curves with the material are divided.
    public var subdivisions: Int

    /// Creates a shader.
    ///
    /// - Parameters:
    ///   - name: The material's name, such as `textures/city/wall1`.
    ///   - surfaceFlags: What the surface is like to walk on and light.
    ///   - contentFlags: What the volume is made of.
    ///   - subdivisions: How finely curves with the material are divided.
    public init(
        name: String,
        surfaceFlags: SurfaceFlags,
        contentFlags: ContentFlags,
        subdivisions: Int
    ) {
        self.name = name
        self.surfaceFlags = surfaceFlags
        self.contentFlags = contentFlags
        self.subdivisions = subdivisions
    }
}

/// A plane of the tree or of a brush (`dplane_t`).
public struct BSPPlane: Equatable, Sendable {
    /// The unit normal.
    public var normal: Vector3
    /// The distance from the origin along the normal.
    public var distance: Float

    /// Creates a plane.
    ///
    /// - Parameters:
    ///   - normal: The unit normal.
    ///   - distance: The distance from the origin along the normal.
    public init(
        normal: Vector3,
        distance: Float
    ) {
        self.normal = normal
        self.distance = distance
    }
}

/// What a surface is made of.
///
/// The reference refuses any other value, so a map has no terrain in this format.
public enum BSPSurfaceKind: Int32, CaseIterable, Sendable {
    /// A flat polygon.
    case planar = 1
    /// A curved patch of `patchWidth` by `patchHeight` control points.
    case patch = 2
    /// Loose triangles.
    case triangleSoup = 3
    /// A flare sprite.
    case flare = 4
}

/// A drawn surface (`dsurface_t`).
public struct BSPSurface: Equatable, Sendable {
    /// The index into the shaders.
    public var shader: Int
    /// The index into the fogs, or -1 for none.
    public var fog: Int
    /// What the surface is made of.
    public var kind: BSPSurfaceKind
    /// The first of its vertices.
    public var firstVertex: Int
    /// How many vertices it has.
    public var vertexCount: Int
    /// The first of its indexes.
    public var firstIndex: Int
    /// How many indexes it has.
    public var indexCount: Int
    /// The lightmap page, or -1 for none.
    public var lightmap: Int
    /// The lightmap's left edge in its page.
    public var lightmapX: Int
    /// The lightmap's top edge in its page.
    public var lightmapY: Int
    /// The lightmap's width in texels.
    public var lightmapWidth: Int
    /// The lightmap's height in texels.
    public var lightmapHeight: Int
    /// The lightmap's origin in the world.
    public var lightmapOrigin: Vector3
    /// The lightmap's s axis (the reference's `lightmapVecs[0]`).
    public var lightmapSVector: Vector3
    /// The lightmap's t axis (`lightmapVecs[1]`).
    public var lightmapTVector: Vector3
    /// The surface's normal for lighting (`lightmapVecs[2]`).
    public var lightmapNormal: Vector3
    /// A patch's control points across.
    public var patchWidth: Int
    /// A patch's control points down.
    public var patchHeight: Int
    /// The surface's subdivision size.
    public var subdivisions: Float

    /// Creates a surface.
    ///
    /// - Parameters:
    ///   - shader: The index into the shaders.
    ///   - fog: The index into the fogs, or -1 for none.
    ///   - kind: What the surface is made of.
    ///   - firstVertex: The first of its vertices.
    ///   - vertexCount: How many vertices it has.
    ///   - firstIndex: The first of its indexes.
    ///   - indexCount: How many indexes it has.
    ///   - lightmap: The lightmap page, or -1 for none.
    ///   - lightmapX: The lightmap's left edge in its page.
    ///   - lightmapY: The lightmap's top edge in its page.
    ///   - lightmapWidth: The lightmap's width in texels.
    ///   - lightmapHeight: The lightmap's height in texels.
    ///   - lightmapOrigin: The lightmap's origin in the world.
    ///   - lightmapSVector: The lightmap's s axis (the reference's `lightmapVecs[0]`).
    ///   - lightmapTVector: The lightmap's t axis (`lightmapVecs[1]`).
    ///   - lightmapNormal: The surface's normal for lighting (`lightmapVecs[2]`).
    ///   - patchWidth: A patch's control points across.
    ///   - patchHeight: A patch's control points down.
    ///   - subdivisions: The surface's subdivision size.
    public init(
        shader: Int,
        fog: Int,
        kind: BSPSurfaceKind,
        firstVertex: Int,
        vertexCount: Int,
        firstIndex: Int,
        indexCount: Int,
        lightmap: Int,
        lightmapX: Int,
        lightmapY: Int,
        lightmapWidth: Int,
        lightmapHeight: Int,
        lightmapOrigin: Vector3,
        lightmapSVector: Vector3,
        lightmapTVector: Vector3,
        lightmapNormal: Vector3,
        patchWidth: Int,
        patchHeight: Int,
        subdivisions: Float
    ) {
        self.shader = shader
        self.fog = fog
        self.kind = kind
        self.firstVertex = firstVertex
        self.vertexCount = vertexCount
        self.firstIndex = firstIndex
        self.indexCount = indexCount
        self.lightmap = lightmap
        self.lightmapX = lightmapX
        self.lightmapY = lightmapY
        self.lightmapWidth = lightmapWidth
        self.lightmapHeight = lightmapHeight
        self.lightmapOrigin = lightmapOrigin
        self.lightmapSVector = lightmapSVector
        self.lightmapTVector = lightmapTVector
        self.lightmapNormal = lightmapNormal
        self.patchWidth = patchWidth
        self.patchHeight = patchHeight
        self.subdivisions = subdivisions
    }
}

/// A vertex of a surface (`drawVert_t`).
public struct BSPDrawVertex: Equatable, Sendable {
    /// The position.
    public var position: Vector3
    /// The texture coordinates.
    public var textureCoordinates: SIMD2<Float>
    /// The lightmap coordinates.
    public var lightmapCoordinates: SIMD2<Float>
    /// The normal.
    public var normal: Vector3
    /// The colour, red, green, blue and alpha.
    public var color: SIMD4<UInt8>

    /// Creates a vertex.
    ///
    /// - Parameters:
    ///   - position: The position.
    ///   - textureCoordinates: The texture coordinates.
    ///   - lightmapCoordinates: The lightmap coordinates.
    ///   - normal: The normal.
    ///   - color: The colour, red, green, blue and alpha.
    public init(
        position: Vector3,
        textureCoordinates: SIMD2<Float>,
        lightmapCoordinates: SIMD2<Float>,
        normal: Vector3,
        color: SIMD4<UInt8>
    ) {
        self.position = position
        self.textureCoordinates = textureCoordinates
        self.lightmapCoordinates = lightmapCoordinates
        self.normal = normal
        self.color = color
    }
}
