// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantFoundation

/// A model as an entity shows it standing still: the first frame of any of the games' model formats.
///
/// A renderer needs nothing else about the format. Every triangle is wound counter-clockwise seen from the
/// front, whatever the file does.
///
/// ```swift
/// let model = try StillModel(md3: bytes, file: "models/mapobjects/lamp.md3")
/// for surface in model.surfaces { draw(surface) }
/// ```
public struct StillModel: Equatable, Sendable {
    /// A corner of a triangle.
    public struct Vertex: Equatable, Sendable {
        /// The place in the model's space, in world units.
        public var position: SIMD3<Float>

        /// The unit direction the surface faces.
        public var normal: SIMD3<Float>

        /// The place in the skin, where 0 to 1 is a whole picture and v goes down the image's rows.
        ///
        /// A surface whose picture repeats goes past that range.
        public var textureCoordinate: SIMD2<Float>

        /// Creates a corner.
        ///
        /// - Parameters:
        ///   - position: The place.
        ///   - normal: The unit normal.
        ///   - textureCoordinate: The place in the skin.
        public init(position: SIMD3<Float>, normal: SIMD3<Float>, textureCoordinate: SIMD2<Float>) {
            self.position = position
            self.normal = normal
            self.textureCoordinate = textureCoordinate
        }
    }

    /// What a surface is painted with.
    public enum Skin: Equatable, Sendable {
        /// A path or shader name in the game's files.
        case file(String)

        /// A picture of its own, as numbers in the game's palette, row by row from the top.
        case indexed(width: Int, height: Int, pixels: [UInt8])

        /// Nothing is named.
        case none
    }

    /// The triangles that share one skin.
    public struct Surface: Equatable, Sendable {
        /// The surface's name, or the picture's for a brush model, or an empty string.
        public var name: String

        /// The corners.
        public var vertices: [Vertex]

        /// Positions in ``vertices``, three to each triangle, counter-clockwise seen from the front.
        public var indices: [UInt32]

        /// The picture.
        public var skin: Skin

        /// Creates a surface.
        ///
        /// - Parameters:
        ///   - name: The name.
        ///   - vertices: The corners.
        ///   - indices: Three corners to each triangle.
        ///   - skin: The picture.
        public init(name: String, vertices: [Vertex], indices: [UInt32], skin: Skin) {
            self.name = name
            self.vertices = vertices
            self.indices = indices
            self.skin = skin
        }
    }

    /// The parts of the model.
    public var surfaces: [Surface]

    /// The box round every vertex, or ``Bounds/empty`` when there are none.
    public var bounds: Bounds

    /// Creates a model from its surfaces, fitting the bounds round them.
    ///
    /// - Parameter surfaces: The surfaces.
    public init(surfaces: [Surface]) {
        self.surfaces = surfaces
        bounds = Bounds(containing: surfaces.lazy.flatMap(\.vertices).map(\.position))
    }

    /// Creates a model from decoded surfaces, refusing numbers that can't be drawn.
    ///
    /// - Parameters:
    ///   - surfaces: The surfaces.
    ///   - file: The file's path, for the error.
    /// - Throws: ``MalformedDataError`` when a position or a texture coordinate is infinite or not a number.
    init(checking surfaces: [Surface], file: String) throws(MalformedDataError) {
        for surface in surfaces {
            let isSound = surface.vertices.allSatisfy { vertex in
                (0..<3).allSatisfy { vertex.position[$0].isFinite } && vertex.textureCoordinate.x.isFinite
                    && vertex.textureCoordinate.y.isFinite
            }
            guard isSound else {
                throw MalformedDataError(
                    file: file, section: "vertices", offset: 0, reason: "a vertex is not a finite number")
            }
        }
        self.init(surfaces: surfaces)
    }

    /// Returns a direction scaled to unit length, or straight up when it has no length.
    ///
    /// - Parameter direction: The direction.
    /// - Returns: The unit normal.
    static func unit(_ direction: SIMD3<Float>) -> SIMD3<Float> {
        let length = (direction * direction).sum().squareRoot()
        return length.isFinite && length > 0 ? direction / length : SIMD3(0, 0, 1)
    }

    /// Turns triangles that are clockwise seen from the front, as id's formats store them, the other way.
    ///
    /// - Parameter indices: Three to each triangle.
    /// - Returns: The same triangles, counter-clockwise.
    static func reversed(_ indices: [UInt32]) -> [UInt32] {
        var turned = indices
        for start in stride(from: 0, to: turned.count - 2, by: 3) { turned.swapAt(start + 1, start + 2) }
        return turned
    }
}

/// Vertices made as triangles first use them, so that one file vertex with two places in the skin becomes two.
struct StillVertexList<Key: Hashable> {
    /// The vertices so far.
    private(set) var vertices: [StillModel.Vertex] = []

    /// The index of each key's vertex.
    private var positions: [Key: UInt32] = [:]

    /// Returns the index of a key's vertex, making it on first use.
    ///
    /// - Parameters:
    ///   - key: What the vertex is made from.
    ///   - make: Makes it.
    /// - Returns: The index.
    mutating func index(of key: Key, make: () -> StillModel.Vertex) -> UInt32 {
        if let index = positions[key] { return index }
        let index = UInt32(vertices.count)
        positions[key] = index
        vertices.append(make())
        return index
    }
}
