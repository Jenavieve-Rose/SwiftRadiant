// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LinearSubdivideMesh and TraceLtm's extra sampling, id's q3map/light.c
import RadiantFoundation

extension LightStage {
    /// Averages each 2 × 2 block of extra samples into one texel (the box filter of `TraceLtm`).
    ///
    /// - Parameters:
    ///   - colors: The samples, index `i * height + j`.
    ///   - width: The number of sample columns, twice the texels'.
    ///   - height: The number of sample rows, twice the texels'.
    /// - Returns: The texels' colours, index `i * (height / 2) + j`.
    static func averagedExtraSamples(_ colors: [Vector3], width: Int, height: Int) -> [Vector3] {
        let texelWidth = width / 2
        let texelHeight = height / 2
        var averaged = [Vector3](repeating: .zero, count: texelWidth * texelHeight)
        for i in 0..<texelWidth {
            for j in 0..<texelHeight {
                let first = (i * 2) * height + j * 2
                let second = first + height
                for k in 0..<3 {
                    let value =
                        Double(colors[first][k]) + Double(colors[first + 1][k]) + Double(colors[second][k])
                        + Double(colors[second + 1][k])
                    averaged[i * texelHeight + j][k] = Float(value / 4)
                }
            }
        }
        return averaged
    }
}

extension LightMesh {
    /// Returns the mesh with every row doubled: the ends kept, and between them points a quarter and three
    /// quarters of the way along each span (`LinearSubdivideMesh`).
    ///
    /// - Returns: A mesh twice as wide.
    func doubledLinearly() -> LightMesh {
        let outWidth = width * 2
        var points = [LightMeshVertex](repeating: self[0, 0], count: outWidth * height)
        for j in 0..<height {
            points[j * outWidth] = self[0, j]
            points[j * outWidth + outWidth - 1] = self[width - 1, j]
            var i = 1
            while i < outWidth - 1 {
                let a = self[i >> 1, j]
                let b = self[(i >> 1) + 1, j]
                points[j * outWidth + i] = Self.blend(a, b, 0.75, 0.25)
                points[j * outWidth + i + 1] = Self.blend(a, b, 0.25, 0.75)
                i += 2
            }
        }
        return LightMesh(width: outWidth, height: height, vertices: points)
    }

    /// Mixes two points' positions and normals with double-precision weights, as id's code does.
    ///
    /// - Parameters:
    ///   - a: The first point.
    ///   - b: The second point.
    ///   - weightA: The first point's weight.
    ///   - weightB: The second point's weight.
    /// - Returns: The mixed point; its normal is normalized and its texture coordinates are zero.
    private static func blend(
        _ a: LightMeshVertex, _ b: LightMeshVertex, _ weightA: Double, _ weightB: Double
    ) -> LightMeshVertex {
        func mix(_ x: Vector3, _ y: Vector3) -> Vector3 {
            Vector3(
                Float(weightA * Double(x.x) + weightB * Double(y.x)),
                Float(weightA * Double(x.y) + weightB * Double(y.y)),
                Float(weightA * Double(x.z) + weightB * Double(y.z)))
        }
        var normal = mix(a.normal, b.normal)
        LightMath.normalize(&normal)
        return LightMeshVertex(position: mix(a.position, b.position), textureCoordinates: .zero, normal: normal)
    }
}
