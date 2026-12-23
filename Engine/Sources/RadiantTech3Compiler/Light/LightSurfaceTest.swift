// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SphereFromBounds, FacetsForTriangleSurface, FacetsForPatch and InitSurfacesForTesting,
// id's q3map/light_trace.c
import RadiantBSP
import RadiantFoundation

/// The alpha channel of a shader's image, which translucent shadows sample (`shaderInfo_t.pixels`).
struct LightAlphaImage: Equatable, Sendable {
    /// The width in pixels.
    var width: Int

    /// The height in pixels.
    var height: Int

    /// One alpha byte per pixel, row by row from the top.
    var alpha: [UInt8]
}

/// A drawn surface prepared for shadow tracing: its bounding sphere and facets (`surfaceTest_t`).
struct LightSurfaceTest: Sendable {
    /// The centre of the bounding sphere.
    var origin: Vector3

    /// The radius of the bounding sphere.
    var radius: Float

    /// Whether the surface is a curved patch, which casts shadows only when patch shadows are on.
    var isPatch: Bool

    /// The facets.
    var facets: [LightFacet]

    /// Whether the shader lets light through where its image is transparent (`SURF_ALPHASHADOW`).
    var alphaShadow: Bool

    /// The shader's image, when it casts translucent shadows and the image could be read.
    var image: LightAlphaImage?

    /// Builds the tests of every surface that casts shadows (`InitSurfacesForTesting`).
    ///
    /// A surface with neither indexes nor patch size, or whose shader is translucent without alpha shadows,
    /// gets `nil`, so light passes through it.
    ///
    /// - Parameters:
    ///   - input: The map being lit.
    ///   - images: The alpha image of a shader, by shader index, when one is known.
    /// - Returns: One test or `nil` per surface.
    static func tests(for input: LightInput, images: [Int: LightAlphaImage]) -> [LightSurfaceTest?] {
        input.surfaces.map { surface in
            if surface.indexCount == 0 && surface.patchWidth == 0 { return nil }
            let shader = input.shaders[surface.shader]
            let alphaShadow = shader.surfaceFlags.contains(.alphaShadow)
            if shader.contentFlags.contains(.translucent) && !alphaShadow { return nil }
            let vertices = input.drawVerts[surface.firstVertex..<(surface.firstVertex + surface.vertexCount)]
            var mins = Vector3(repeating: 99999)
            var maxs = Vector3(repeating: -99999)
            for vertex in vertices {
                mins = pointwiseMin(mins, vertex.position)
                maxs = pointwiseMax(maxs, vertex.position)
            }
            let origin = (mins + maxs) * 0.5
            let isPatch = surface.kind == .patch
            let facets: [LightFacet]
            switch surface.kind {
            case .planar, .triangleSoup: facets = triangleFacets(surface, input)
            case .patch: facets = patchFacets(surface, input)
            default: facets = []
            }
            return LightSurfaceTest(
                origin: origin, radius: LightMath.length(maxs - origin), isPatch: isPatch, facets: facets,
                alphaShadow: alphaShadow, image: alphaShadow ? images[surface.shader] : nil)
        }
    }

    /// Returns a draw vertex as a mesh point.
    ///
    /// - Parameter vertex: The draw vertex.
    /// - Returns: The point.
    static func meshVertex(_ vertex: BSPDrawVertex) -> LightMeshVertex {
        LightMeshVertex(position: vertex.position, textureCoordinates: vertex.textureCoordinates, normal: vertex.normal)
    }

    /// Returns the facets of a triangle surface, joining pairs of triangles into quads where they make one
    /// (`FacetsForTriangleSurface`).
    ///
    /// - Parameters:
    ///   - surface: The surface.
    ///   - input: The map.
    /// - Returns: The facets.
    private static func triangleFacets(_ surface: BSPSurface, _ input: LightInput) -> [LightFacet] {
        let triangleCount = surface.indexCount / 3
        func index(_ i: Int) -> Int { input.drawIndexes[surface.firstIndex + i] }
        func vertex(_ i: Int) -> LightMeshVertex { meshVertex(input.drawVerts[surface.firstVertex + i]) }
        var facets: [LightFacet] = []
        var i = 0
        while i < triangleCount {
            let (i1, i2, i3) = (index(i * 3), index(i * 3 + 1), index(i * 3 + 2))
            if i != triangleCount - 1 && index(i * 3 + 3) == i3 && index(i * 3 + 4) == i2,
                let quad = LightFacet(vertex(i1), vertex(i2), vertex(index(i * 3 + 5)), vertex(i3))
            {
                facets.append(quad)
                i += 2
                continue
            }
            if let triangle = LightFacet(vertex(i1), vertex(i2), vertex(i3)) { facets.append(triangle) }
            i += 1
        }
        return facets
    }

    /// Returns the mesh a patch's facets and lightmap samples come from: subdivided to within 8 units of
    /// the curve, put on the curve, given normals, and stripped of straight rows and columns.
    ///
    /// - Parameters:
    ///   - surface: The patch.
    ///   - input: The map.
    /// - Returns: The mesh.
    static func patchMesh(_ surface: BSPSurface, _ input: LightInput) -> LightMesh {
        let points = input.drawVerts[surface.firstVertex..<(surface.firstVertex + surface.vertexCount)]
        let source = LightMesh(width: surface.patchWidth, height: surface.patchHeight, vertices: points.map(meshVertex))
        var mesh = source.subdivided(maximumError: 8, minimumLength: 999)
        mesh.putOnCurve()
        mesh.makeNormals()
        return mesh.removingLinearColumnsAndRows()
    }

    /// Returns the facets of a patch, a quad or two triangles per cell of its mesh (`FacetsForPatch`).
    ///
    /// - Parameters:
    ///   - surface: The patch.
    ///   - input: The map.
    /// - Returns: The facets.
    private static func patchFacets(_ surface: BSPSurface, _ input: LightInput) -> [LightFacet] {
        let mesh = patchMesh(surface, input)
        var facets: [LightFacet] = []
        guard mesh.width > 1 && mesh.height > 1 else { return [] }
        for i in 0..<(mesh.width - 1) {
            for j in 0..<(mesh.height - 1) {
                let v1 = mesh[i, j]
                let v2 = mesh[i + 1, j]
                let v3 = mesh[i + 1, j + 1]
                let v4 = mesh[i, j + 1]
                if let quad = LightFacet(v1, v4, v3, v2) {
                    facets.append(quad)
                    continue
                }
                if let first = LightFacet(v1, v4, v3) { facets.append(first) }
                if let second = LightFacet(v1, v3, v2) { facets.append(second) }
            }
        }
        return facets
    }
}
