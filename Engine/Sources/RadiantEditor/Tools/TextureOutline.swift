// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantGeometry
import RadiantMap

/// Where the chosen faces and curves lie on their picture, which the UV editor shows.
///
/// Places are counted in pictures, across and down: a wall from 0 to 2 shows its picture twice.
public struct TextureOutline: Equatable, Sendable {
    /// The texture's name.
    ///
    /// Faces with another aren't shown.
    public let texture: String

    /// The picture's width and height in pixels.
    public let pictureSize: SIMD2<Double>

    /// The corners of each wall.
    public let walls: [[SIMD2<Double>]]

    /// The lines between the points of each curve, along its columns and its rows.
    public let nets: [[SIMD2<Double>]]

    /// The smallest place that is covered.
    public let low: SIMD2<Double>

    /// The largest place that is covered.
    public let high: SIMD2<Double>

    /// The middle of what is covered, which a turn goes around.
    public var center: SIMD2<Double> { (low + high) / 2 }

    /// Every corner and point.
    var points: [SIMD2<Double>] { (walls + nets).flatMap(\.self) }
}

/// What can be taken hold of in the UV editor.
public enum TextureHandle: Hashable, Sendable {
    /// The wall itself, to shift it.
    case inside

    /// A side or a corner of the box around it, to scale it: −1 or 1 along each axis that it moves along, and 0 along
    /// the other.
    case edge(SIMD2<Double>)

    /// The ring around it, to turn it.
    case ring
}

/// The chosen faces and curves with one texture, with all it takes to move them on their picture.
struct TexturedSurfaces {
    /// A face.
    struct Wall {
        /// Which one it is.
        let id: MapFaceID

        /// Its shape.
        let shape: BrushShape.Face

        /// How its texture lies.
        var projection: MapFaceProjection
    }

    /// The faces.
    var walls: [Wall]

    /// The curves.
    var curves: [MapDocument.Patch]

    /// The texture's name.
    let texture: String

    /// The picture's width and height in pixels.
    let pictureSize: SIMD2<Double>

    /// How the map's game reads the numbers.
    let dialect: MapDialect

    /// Finds the chosen faces, or else the selected curves, that have the first one's texture.
    ///
    /// - Parameters:
    ///   - faces: The chosen faces.
    ///   - selection: The selected objects. The faces of a brush that is selected as a whole aren't meant: they would lie
    ///     on each other.
    ///   - document: The map.
    ///   - size: Returns the size of a texture's picture.
    init?(
        faces: Set<MapFaceID>, selection: Set<MapDocument.ObjectID>, in document: MapDocument,
        size: (String) -> SIMD2<Double>
    ) {
        dialect = document.dialect
        var (walls, curves, texture): ([Wall], [MapDocument.Patch], String?) = ([], [], nil)
        if faces.isEmpty {
            for patch in document.patches(of: selection).map(\.patch) {
                texture = texture ?? patch.shape.texture
                if patch.shape.texture == texture { curves.append(patch) }
            }
        } else {
            let chosen = Dictionary(grouping: faces, by: \.brush).mapValues { $0.map(\.index).sorted() }
            for case .brush(let brush) in document.entities.lazy.flatMap(\.primitives) {
                guard let indexes = chosen[brush.id] else { continue }
                let shape = BrushShape(brush, dialect: document.dialect)
                for index in indexes where brush.faces.indices.contains(index) {
                    let face = brush.faces[index]
                    guard let wall = shape.faces.first(where: { $0.index == index }) else { continue }
                    texture = texture ?? face.texture
                    guard face.texture == texture else { continue }
                    walls.append(
                        Wall(id: MapFaceID(brush: brush.id, index: index), shape: wall, projection: face.projection))
                }
            }
        }
        guard let texture else { return nil }
        (self.walls, self.curves, self.texture) = (walls, curves, texture)
        pictureSize = size(texture)
    }

    /// The size of the picture where a turn is measured: on the first wall in the map's units, or for a curve in pixels.
    var unit: SIMD2<Double> { walls.first?.projection.unit(pictureSize: pictureSize) ?? pictureSize }

    /// Where they lie on the picture.
    var outline: TextureOutline {
        let corners = walls.map { wall in
            let placement = TexturePlacement(wall.projection, on: wall.shape.plane, dialect: dialect)
            return wall.shape.corners.map { placement.coordinate(at: $0, pictureSize: pictureSize) }
        }
        let nets = curves.flatMap { curve in
            let columns = curve.shape.columns.map { $0.map(\.textureCoordinate) }
            return columns + (0..<curve.shape.height).map { row in columns.map { $0[row] } }
        }
        let points = (corners + nets).joined()
        let first = points.first ?? .zero
        return TextureOutline(
            texture: texture, pictureSize: pictureSize, walls: corners, nets: nets,
            low: points.reduce(first, pointwiseMin), high: points.reduce(first, pointwiseMax))
    }

    /// Returns them after a change.
    ///
    /// - Parameter change: The change.
    /// - Returns: The faces and curves with their new placements.
    func changed(by change: TextureChange) -> TexturedSurfaces {
        var new = self
        for index in walls.indices {
            new.walls[index].projection = walls[index].projection.changed(
                by: change, on: walls[index].shape, pictureSize: pictureSize, dialect: dialect)
        }
        for index in curves.indices {
            new.curves[index].shape = curves[index].shape.changed(by: change, pictureSize: pictureSize)
        }
        return new
    }
}
