// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_GenerateBoundaryForPoints, TextureMatrixFromPoints, CM_GenerateFacetFor3Points and
// CM_GenerateFacetFor4Points, id's q3map/light_trace.c
import RadiantFoundation

/// A flat triangle or quad of a surface that shadows are traced against (`cFacet_t`, `q3map/light.h`).
struct LightFacet: Equatable, Sendable {
    /// The facet's plane: unit normal in `xyz`, distance in `w`.
    var surface: SIMD4<Float>

    /// The planes of the edges, 3 or 4 of them; a point in front of one is outside the facet.
    var boundaries: [SIMD4<Float>]

    /// The corners, which area lights are built from.
    var points: [Vector3]

    /// The rows giving texture `s` and `t` from a point, for translucent shadows.
    var textureMatrix: (SIMD4<Float>, SIMD4<Float>)

    /// How far off the first plane a quad's fourth point may lie (`PLANAR_EPSILON`).
    static let planarEpsilon: Float = 0.1

    /// Returns whether two facets are equal.
    ///
    /// - Parameters:
    ///   - lhs: A facet.
    ///   - rhs: Another facet.
    /// - Returns: Whether every field is equal.
    static func == (lhs: LightFacet, rhs: LightFacet) -> Bool {
        lhs.surface == rhs.surface && lhs.boundaries == rhs.boundaries && lhs.points == rhs.points
            && lhs.textureMatrix.0 == rhs.textureMatrix.0 && lhs.textureMatrix.1 == rhs.textureMatrix.1
    }

    /// Creates a triangle facet, or returns `nil` for a degenerate triangle (`CM_GenerateFacetFor3Points`).
    ///
    /// - Parameters:
    ///   - a: The first corner.
    ///   - b: The second corner.
    ///   - c: The third corner.
    init?(_ a: LightMeshVertex, _ b: LightMeshVertex, _ c: LightMeshVertex) {
        guard let plane = LightMath.plane(a.position, b.position, c.position) else { return nil }
        surface = plane
        boundaries = [
            Self.boundary(plane, a.position, b.position), Self.boundary(plane, b.position, c.position),
            Self.boundary(plane, c.position, a.position),
        ]
        points = [a.position, b.position, c.position]
        textureMatrix = Self.textureMatrix(a, b, c)
    }

    /// Creates a quad facet, or returns `nil` when the four corners are not one flat convex quad
    /// (`CM_GenerateFacetFor4Points`).
    ///
    /// - Parameters:
    ///   - a: The first corner.
    ///   - b: The second corner.
    ///   - c: The third corner.
    ///   - d: The fourth corner.
    init?(_ a: LightMeshVertex, _ b: LightMeshVertex, _ c: LightMeshVertex, _ d: LightMeshVertex) {
        guard let plane = LightMath.plane(a.position, b.position, c.position) else { return nil }
        let distance = GeometryMath.wideDot(d.position, Vector3(plane.x, plane.y, plane.z)) - Double(plane.w)
        if abs(Float(distance)) > Self.planarEpsilon { return nil }
        let corners = [a.position, b.position, c.position, d.position]
        let normal = Vector3(plane.x, plane.y, plane.z)
        for i in 1..<4 {
            guard let other = LightMath.plane(corners[i], corners[(i + 1) % 4], corners[(i + 2) % 4]),
                GeometryMath.wideDot(normal, Vector3(other.x, other.y, other.z)) >= 0.9
            else { return nil }
        }
        surface = plane
        boundaries = (0..<4).map { Self.boundary(plane, corners[$0], corners[($0 + 1) % 4]) }
        points = corners
        textureMatrix = Self.textureMatrix(a, b, c)
    }

    /// Returns the plane through an edge, perpendicular to the facet (`CM_GenerateBoundaryForPoints`).
    ///
    /// - Parameters:
    ///   - plane: The facet's plane.
    ///   - a: The edge's start.
    ///   - b: The edge's end.
    /// - Returns: The boundary plane, facing out of the facet.
    private static func boundary(_ plane: SIMD4<Float>, _ a: Vector3, _ b: Vector3) -> SIMD4<Float> {
        var normal = GeometryMath.cross(Vector3(plane.x, plane.y, plane.z), b - a)
        LightMath.normalize(&normal)
        return SIMD4(normal, GeometryMath.dot(a, normal))
    }

    /// Solves for the rows that give texture coordinates from a point (`TextureMatrixFromPoints`).
    ///
    /// - Parameters:
    ///   - a: The first corner.
    ///   - b: The second corner.
    ///   - c: The third corner.
    /// - Returns: The `s` row and the `t` row; each has 0 in `w`.
    private static func textureMatrix(
        _ a: LightMeshVertex, _ b: LightMeshVertex, _ c: LightMeshVertex
    ) -> (SIMD4<Float>, SIMD4<Float>) {
        func row(_ axis: Int) -> SIMD4<Float> {
            var m = [
                SIMD4(a.position, a.textureCoordinates[axis]), SIMD4(b.position, b.textureCoordinates[axis]),
                SIMD4(c.position, c.textureCoordinates[axis]),
            ]
            if abs(m[1].x) > abs(m[0].x) && abs(m[1].x) > abs(m[2].x) {
                m.swapAt(0, 1)
            } else if abs(m[2].x) > abs(m[0].x) && abs(m[2].x) > abs(m[1].x) {
                m.swapAt(0, 2)
            }
            m[0] *= 1 / m[0].x
            m[1] -= m[0] * m[1].x
            m[2] -= m[0] * m[2].x
            if abs(m[2].y) > abs(m[1].y) { m.swapAt(1, 2) }
            let scale = 1 / m[1].y
            m[1] *= scale
            m[2] -= m[1] * m[2].y
            m[2] *= 1 / m[2].z
            let z = m[2].w
            let y = m[1].w - z * m[1].z
            let x = m[0].w - z * m[0].z - y * m[0].y
            return SIMD4(x, y, z, 0)
        }
        return (row(0), row(1))
    }
}
