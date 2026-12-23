// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: mapDrawSurface_t, AllocDrawSurf and DrawSurfaceForSide, id's q3map/qbsp.h and q3map/surface.c

/// The brush side a planar surface came from.
struct SideReference: Equatable, Sendable {
    /// The brush's number in its entity's list.
    var brush: Int

    /// The side's number in the brush.
    var side: Int

    /// The plane the surface faces; a fog's inside face has the side's plane flipped.
    var plane: Int
}

/// A surface before it is written out (`mapDrawSurface_t`).
struct DrawSurface: Sendable {
    /// The surface's kind.
    enum Kind: Sendable {
        /// A polygon from a brush side.
        case face(SideReference)
        /// A patch mesh.
        case patch(width: Int, height: Int)
        /// A light flare at a surface light.
        case flare
        /// A static model baked into the map, a triangle soup with its own indexes (`miscModel`).
        case model(indexes: [Int])
    }

    /// The kind and, for a face, its side.
    var kind: Kind

    /// The shader's index in the shader table.
    var shader: Int

    /// The vertices; none when the surface was replaced.
    var verts: [DrawVertex] = []

    /// The fog's number, or -1.
    var fog = -1

    /// The lightmap's number, or -1 (none) or -3 (lit by vertex).
    var lightmap = -1

    /// The lightmap block's place and size.
    var lightmapRectangle = SIMD4<Int32>.zero

    /// The lightmap's world origin.
    var lightmapOrigin = Vec3.zero

    /// The lightmap's s and t world vectors and the normal; a patch keeps its group's bounds in the first two.
    var lightmapVectors = [Vec3](repeating: .zero, count: 3)

    /// The patch's subdivision setting from the map, for Ritual's surface record.
    var subdivisions: Float = 0

    /// For a face whose t-junctions were fixed, each vertex's slot in q3map's `FixSurfaceJunctions` array:
    /// the slot for a vertex of the face, minus one minus the slot for an added one; empty otherwise.
    var junctionSlots: [Int] = []

    /// Whether the surface is a patch.
    var isPatch: Bool {
        if case .patch = kind { return true }
        return false
    }

    /// Whether the surface is a baked static model.
    var isModel: Bool {
        if case .model = kind { return true }
        return false
    }

    /// The side the surface came from, for a face.
    var side: SideReference? {
        if case .face(let reference) = kind { return reference }
        return nil
    }
}

extension GeometryCompile {
    /// The snapping grid for face vertices (`SNAP_FLOAT_TO_INT`).
    static let snapGrid: Float = 8

    /// A surface for a polygon on a brush side, its vertices snapped to an eighth of a unit and textured by the
    /// side's projection (`DrawSurfaceForSide`).
    ///
    /// A texture coordinate is worked out in `double` and stored once, as Ritual's x87 build keeps it in a
    /// register. A moved brush's point is measured where it lies in the world, never through a shift moved with
    /// the brush, whose rounding would show.
    ///
    /// - Parameters:
    ///   - reference: The side.
    ///   - winding: The polygon.
    ///   - brushes: The entity's brushes.
    ///   - isSnapped: Whether to snap the vertices; a face cut by a fog keeps its points (`ChopFaceByBrush`).
    /// - Returns: The surface.
    func surface(for reference: SideReference, winding: Winding, brushes: [Brush], isSnapped: Bool = true)
        -> DrawSurface
    {
        let side = brushes[reference.brush].sides[reference.side]
        let shader = side.shader ?? 0
        let info = shaders[shader]
        let normal = planes[reference.plane].normal
        var mins = SIMD2<Float>(repeating: 99999)
        var verts: [DrawVertex] = []
        for point in winding.points {
            var vertex = DrawVertex()
            vertex.xyz = point
            for axis in 0..<3 where isSnapped {
                vertex.xyz[axis] = Float(
                    (1.0 / Double(Self.snapGrid)) * (Double(point[axis] * Self.snapGrid) + 0.5).rounded(.down))
            }
            let vectors = side.textureVectors
            let world = vertex.xyz + side.textureOrigin
            vertex.st.x = Float(
                (Double(vectors.0.w) + GeometryMath.wideDot(SIMD3(vectors.0.x, vectors.0.y, vectors.0.z), world))
                    / Double(info.width))
            vertex.st.y = Float(
                (Double(vectors.1.w) + GeometryMath.wideDot(SIMD3(vectors.1.x, vectors.1.y, vectors.1.z), world))
                    / Double(info.height))
            mins = pointwiseMin(mins, vertex.st)
            vertex.normal = normal
            verts.append(vertex)
        }
        if !info.globalTexture {
            let floor = SIMD2(Float(Double(mins.x).rounded(.down)), Float(Double(mins.y).rounded(.down)))
            for index in verts.indices { verts[index].st -= floor }
        }
        return DrawSurface(kind: .face(reference), shader: shader, verts: verts)
    }
}
