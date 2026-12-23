// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LerpDrawVert, LerpDrawVertAmount, TransposeMesh, MakeMeshNormals and PutMeshOnCurve,
// id's q3map/mesh.c
import RadiantFoundation

/// A point of a patch mesh as the light stage needs it: position, texture coordinates and normal.
struct LightMeshVertex: Equatable, Sendable {
    /// The position in the world (`xyz`).
    var position: Vector3

    /// The texture coordinates (`st`), which translucent shadows read.
    var textureCoordinates: SIMD2<Float>

    /// The unit normal, or zero until ``LightMesh/makeNormals()`` sets it.
    var normal: Vector3

    /// Returns the point halfway between two points (`LerpDrawVert`).
    ///
    /// The normal is not interpolated, as in id's code; ``LightMesh/makeNormals()`` sets it later.
    ///
    /// - Parameters:
    ///   - a: The first point.
    ///   - b: The second point.
    /// - Returns: The middle point.
    static func midpoint(_ a: LightMeshVertex, _ b: LightMeshVertex) -> LightMeshVertex {
        LightMeshVertex(
            position: (a.position + b.position) * 0.5,
            textureCoordinates: (a.textureCoordinates + b.textureCoordinates) * 0.5,
            normal: .zero)
    }

    /// Returns a point part of the way from one point to another (`LerpDrawVertAmount`).
    ///
    /// - Parameters:
    ///   - a: The start.
    ///   - b: The end.
    ///   - amount: The fraction of the way, 0 at `a` and 1 at `b`.
    /// - Returns: The point, with its normal interpolated and normalised.
    static func lerp(_ a: LightMeshVertex, _ b: LightMeshVertex, _ amount: Float) -> LightMeshVertex {
        var normal = LightMath.between(a.normal, b.normal, Double(amount))
        LightMath.normalize(&normal)
        return LightMeshVertex(
            position: LightMath.between(a.position, b.position, Double(amount)),
            textureCoordinates: a.textureCoordinates + (b.textureCoordinates - a.textureCoordinates) * amount,
            normal: normal)
    }
}

/// A grid of points of a curved patch (`mesh_t`, `q3map/mesh.h`), stored row by row.
struct LightMesh: Equatable, Sendable {
    /// The number of points in a row.
    var width: Int

    /// The number of rows.
    var height: Int

    /// The points, `width` × `height`, row by row.
    var vertices: [LightMeshVertex]

    /// The largest number of points a subdivided mesh may have along one side (`MAX_EXPANDED_AXIS`).
    static let maximumExpandedAxis = 128

    /// The eight neighbour directions `MakeMeshNormals` walks, clockwise from +y (`neighbors`).
    private static let neighbours: [(Int, Int)] = [
        (0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1),
    ]

    /// Returns the point in a column and a row.
    ///
    /// - Parameters:
    ///   - column: The column, from 0.
    ///   - row: The row, from 0.
    /// - Returns: The point.
    subscript(column: Int, row: Int) -> LightMeshVertex {
        get { vertices[row * width + column] }
        set { vertices[row * width + column] = newValue }
    }

    /// The mesh with its rows and columns swapped (`TransposeMesh`).
    var transposed: LightMesh {
        var points: [LightMeshVertex] = []
        points.reserveCapacity(vertices.count)
        for column in 0..<width {
            for row in 0..<height { points.append(self[column, row]) }
        }
        return LightMesh(width: height, height: width, vertices: points)
    }

    /// Moves the approximating points onto the curve they shape (`PutMeshOnCurve`).
    mutating func putOnCurve() {
        for column in 0..<width {
            for row in stride(from: 1, to: height, by: 2) {
                self[column, row].position = Self.onCurve(
                    self[column, row].position, self[column, row + 1].position, self[column, row - 1].position)
            }
        }
        for row in 0..<height {
            for column in stride(from: 1, to: width, by: 2) {
                self[column, row].position = Self.onCurve(
                    self[column, row].position, self[column + 1, row].position, self[column - 1, row].position)
            }
        }
    }

    /// Returns the curve's point for a control point between two others, rounded once at the end.
    ///
    /// - Parameters:
    ///   - point: The control point.
    ///   - after: The next control point.
    ///   - before: The control point before.
    /// - Returns: The point on the curve.
    private static func onCurve(_ point: Vector3, _ after: Vector3, _ before: Vector3) -> Vector3 {
        func channel(_ axis: Int) -> Float {
            let previous = (Double(point[axis]) + Double(after[axis])) * 0.5
            let next = (Double(point[axis]) + Double(before[axis])) * 0.5
            return Float((previous + next) * 0.5)
        }
        return Vector3(channel(0), channel(1), channel(2))
    }

    /// Sets each point's normal from the directions to its neighbours (`MakeMeshNormals`).
    ///
    /// A mesh whose first and last columns (or rows) meet is treated as wrapping around.
    mutating func makeNormals() {
        let wrapWidth = (0..<height).allSatisfy {
            LightMath.length(self[0, $0].position - self[width - 1, $0].position) <= 1
        }
        let wrapHeight = (0..<width).allSatisfy {
            LightMath.length(self[$0, 0].position - self[$0, height - 1].position) <= 1
        }
        for column in 0..<width {
            for row in 0..<height {
                let around = neighbourDirections(column, row, wrapWidth: wrapWidth, wrapHeight: wrapHeight)
                var sum = Vector3.zero
                for k in 0..<8 {
                    guard let first = around[k], let second = around[(k + 1) & 7] else { continue }
                    var normal = GeometryMath.cross(second, first)
                    if LightMath.normalize(&normal) == 0 { continue }
                    sum = normal + sum
                }
                LightMath.normalize(&sum)
                self[column, row].normal = sum
            }
        }
    }

    /// Returns the unit directions from a point to its nearest distinct neighbour in each of eight directions.
    ///
    /// - Parameters:
    ///   - column: The point's column.
    ///   - row: The point's row.
    ///   - wrapWidth: Whether the rows wrap around.
    ///   - wrapHeight: Whether the columns wrap around.
    /// - Returns: Eight directions, `nil` where the edge of the patch comes first.
    private func neighbourDirections(_ column: Int, _ row: Int, wrapWidth: Bool, wrapHeight: Bool) -> [Vector3?] {
        let base = self[column, row].position
        return Self.neighbours.map { step in
            for distance in 1...3 {
                var x = column + step.0 * distance
                var y = row + step.1 * distance
                if wrapWidth {
                    if x < 0 { x = width - 1 + x } else if x >= width { x = 1 + x - width }
                }
                if wrapHeight {
                    if y < 0 { y = height - 1 + y } else if y >= height { y = 1 + y - height }
                }
                if x < 0 || x >= width || y < 0 || y >= height { return nil }
                var direction = self[x, y].position - base
                if LightMath.normalize(&direction) != 0 { return direction }
            }
            return nil
        }
    }
}
