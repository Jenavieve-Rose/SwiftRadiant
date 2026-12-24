// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation

@testable import RadiantGeometry
@testable import RadiantMap

/// Small brushes and maps that the shape tests are made from.
enum ShapeSamples {
    /// How Quake III reads a map, without rounding.
    static let dialect = MapDialect.everything

    /// Makes a face from three points of its plane, clockwise when seen from outside, as the editors write them.
    ///
    /// - Parameters:
    ///   - first: The first point.
    ///   - second: The second point.
    ///   - third: The third point.
    ///   - projection: How the texture lies.
    /// - Returns: The face.
    static func face(
        _ first: MapPoint, _ second: MapPoint, _ third: MapPoint,
        projection: MapFaceProjection = .standard(MapTextureProjection(shift: .zero, rotation: 0, scale: .one))
    ) -> MapDocument.Face {
        MapDocument.Face(points: MapPlanePoints(first, second, third), texture: "sample", projection: projection)
    }

    /// Makes the six faces of a box: its top, bottom, east, west, north and south.
    ///
    /// - Parameter box: The box.
    /// - Returns: The faces.
    static func faces(of box: MapBox) -> [MapDocument.Face] {
        let (low, high) = (box.minimum, box.maximum)
        return [
            face([low.x, high.y, high.z], [high.x, high.y, high.z], [high.x, low.y, high.z]),
            face([high.x, low.y, low.z], [high.x, high.y, low.z], [low.x, high.y, low.z]),
            face([high.x, low.y, high.z], [high.x, high.y, high.z], [high.x, high.y, low.z]),
            face([low.x, high.y, low.z], [low.x, high.y, high.z], [low.x, low.y, high.z]),
            face([high.x, high.y, low.z], [high.x, high.y, high.z], [low.x, high.y, high.z]),
            face([low.x, low.y, high.z], [high.x, low.y, high.z], [high.x, low.y, low.z]),
        ]
    }

    /// Makes a brush that fills a box.
    ///
    /// - Parameters:
    ///   - minimum: The corner with the smallest coordinates.
    ///   - maximum: The corner with the largest coordinates.
    /// - Returns: The brush.
    static func box(_ minimum: MapPoint, _ maximum: MapPoint) -> MapDocument.Brush {
        MapDocument.Brush(faces: faces(of: MapBox(minimum: minimum, maximum: maximum)))
    }

    /// Works out a brush's shape without rounding.
    ///
    /// - Parameter faces: The faces.
    /// - Returns: The shape.
    static func shape(_ faces: [MapDocument.Face]) -> BrushShape {
        BrushShape(MapDocument.Brush(faces: faces), dialect: dialect)
    }

    /// Makes a patch from rows of points.
    ///
    /// - Parameter rows: The points, row by row.
    /// - Returns: The patch, its texture once across it.
    static func patch(rows: [[MapPoint]]) -> MapPatch {
        let (width, height) = (rows[0].count, rows.count)
        let columns = (0..<width).map { column in
            (0..<height).map { row in
                MapPatchVertex(
                    position: rows[row][column],
                    textureCoordinate: [Double(column) / Double(width - 1), Double(row) / Double(height - 1)])
            }
        }
        return MapPatch(
            texture: "sample", width: width, height: height,
            flags: MapSurfaceFlags(contents: 0, surfaceFlags: 0, value: 0), settings: [], columns: columns)
    }

    /// Works out points of a curve's surface, exactly and not by way of triangles.
    ///
    /// - Parameters:
    ///   - patch: The curve.
    ///   - steps: How many points to take along each span of three control points.
    /// - Returns: The points, column by column.
    static func surface(_ patch: MapPatch, steps: Int = 4) -> [[MapPatchVertex]] {
        let places = { (count: Int) in
            (0...((count - 1) / 2 * steps)).map { step -> (first: Int, weights: SIMD3<Double>) in
                let span = min(step / steps, (count - 1) / 2 - 1)
                let part = Double(step - span * steps) / Double(steps)
                return (span * 2, [(1 - part) * (1 - part), 2 * part * (1 - part), part * part])
            }
        }
        let rows = places(patch.height)
        return places(patch.width).map { across in
            rows.map { along in
                var (position, coordinate) = (MapPoint.zero, SIMD2<Double>.zero)
                for column in 0..<3 {
                    for row in 0..<3 {
                        let vertex = patch.columns[across.first + column][along.first + row]
                        let weight = across.weights[column] * along.weights[row]
                        position += vertex.position * weight
                        coordinate += vertex.textureCoordinate * weight
                    }
                }
                return MapPatchVertex(position: position, textureCoordinate: coordinate)
            }
        }
    }
}
