// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: MakeMeshNormals, id's q3map/mesh.c

extension Mesh {
    /// The eight directions to a vertex's neighbours (`neighbors`).
    private static let neighbours: [SIMD2<Int>] = [
        SIMD2(0, 1), SIMD2(1, 1), SIMD2(1, 0), SIMD2(1, -1), SIMD2(0, -1), SIMD2(-1, -1), SIMD2(-1, 0), SIMD2(-1, 1),
    ]

    /// Sets each vertex's normal from the directions to its neighbours, wrapping round closed meshes
    /// (`MakeMeshNormals`).
    mutating func makeNormals() {
        let wrapWidth = (0..<height).allSatisfy { GeometryMath.length(self[0, $0].xyz - self[width - 1, $0].xyz) <= 1 }
        let wrapHeight = (0..<width).allSatisfy { GeometryMath.length(self[$0, 0].xyz - self[$0, height - 1].xyz) <= 1 }
        for column in 0..<width {
            for row in 0..<height {
                let around = neighbourDirections(
                    column: column, row: row, wrapWidth: wrapWidth, wrapHeight: wrapHeight)
                var sum = Vec3.zero
                for index in 0..<8 {
                    guard let first = around[index], let second = around[(index + 1) & 7] else { continue }
                    let normal = GeometryMath.normalize(GeometryMath.cross(second, first))
                    if normal.length == 0 { continue }
                    sum = normal.vector + sum
                }
                self[column, row].normal = GeometryMath.normalize(sum).vector
            }
        }
    }

    /// The unit direction to the nearest distinct vertex in each of the eight directions, `nil` at an edge.
    ///
    /// - Parameters:
    ///   - column: The vertex's column.
    ///   - row: The vertex's row.
    ///   - wrapWidth: Whether the first and last columns meet.
    ///   - wrapHeight: Whether the first and last rows meet.
    /// - Returns: Eight directions.
    private func neighbourDirections(column: Int, row: Int, wrapWidth: Bool, wrapHeight: Bool) -> [Vec3?] {
        let base = self[column, row].xyz
        var around = [Vec3?](repeating: nil, count: 8)
        for index in 0..<8 {
            for distance in 1...3 {
                var x = column + Self.neighbours[index].x * distance
                var y = row + Self.neighbours[index].y * distance
                if wrapWidth {
                    if x < 0 { x = width - 1 + x } else if x >= width { x = 1 + x - width }
                }
                if wrapHeight {
                    if y < 0 { y = height - 1 + y } else if y >= height { y = 1 + y - height }
                }
                if x < 0 || x >= width || y < 0 || y >= height { break }
                let direction = GeometryMath.normalize(self[x, y].xyz - base)
                if direction.length == 0 { continue }
                around[index] = direction.vector
                break
            }
        }
        return around
    }
}
