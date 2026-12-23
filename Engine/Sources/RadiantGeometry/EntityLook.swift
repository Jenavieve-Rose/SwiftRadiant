// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// How an entity without brushes is shown: a box, with a model or a light's shape in it.
///
/// ```swift
/// let look = EntityLook(box: box.moved(by: origin), direction: [1, 0, 0])
/// ```
public struct EntityLook: Equatable, Sendable {
    /// The box that is clicked and that the flat views draw.
    public var box: MapBox

    /// A Boolean value that indicates whether it is a light, shown as a double pyramid instead of a box.
    public var isLight = false

    /// The model shown in the box's place, or `nil`.
    public var model: PlacedModel?

    /// The direction the entity faces, one unit long, or `nil` when it says none.
    public var direction: SIMD3<Double>?

    /// Creates a look.
    ///
    /// - Parameters:
    ///   - box: The box, in the map's space.
    ///   - isLight: A Boolean value that indicates whether it is a light.
    ///   - model: The model.
    ///   - direction: The direction the entity faces.
    public init(
        box: MapBox, isLight: Bool = false, model: PlacedModel? = nil, direction: SIMD3<Double>? = nil
    ) {
        self.box = box
        self.isLight = isLight
        self.model = model
        self.direction = direction
    }
}

/// The triangles of a model, shared by every entity that shows it.
public final class ModelMesh: Equatable, Sendable {
    /// A corner of a triangle.
    public struct Vertex: Equatable, Sendable {
        /// The place in the model's space.
        public let position: SIMD3<Double>

        /// The direction the surface faces, one unit long.
        public let normal: SIMD3<Double>

        /// The place on the picture, from 0 to 1.
        public let place: SIMD2<Double>

        /// Creates a corner.
        ///
        /// - Parameters:
        ///   - position: The place in the model's space.
        ///   - normal: The direction the surface faces.
        ///   - place: The place on the picture.
        public init(position: SIMD3<Double>, normal: SIMD3<Double>, place: SIMD2<Double>) {
            self.position = position
            self.normal = normal
            self.place = place
        }
    }

    /// The triangles with one picture.
    public struct Surface: Equatable, Sendable {
        /// The picture's name, or `nil` for the entity's own colour.
        public let texture: String?

        /// The corners.
        public let vertices: [Vertex]

        /// Three corners for each triangle, counter-clockwise from the front.
        public let indices: [UInt32]

        /// Creates a surface.
        ///
        /// - Parameters:
        ///   - texture: The picture's name.
        ///   - vertices: The corners.
        ///   - indices: Three corners for each triangle.
        public init(texture: String?, vertices: [Vertex], indices: [UInt32]) {
            self.texture = texture
            self.vertices = vertices
            self.indices = indices
        }
    }

    /// The parts of the model.
    public let surfaces: [Surface]

    /// The box around the model, in its own space.
    public let box: MapBox

    /// Creates a mesh.
    ///
    /// - Parameter surfaces: The parts of the model.
    public init(surfaces: [Surface]) {
        self.surfaces = surfaces
        box = MapBox(containing: surfaces.lazy.flatMap(\.vertices).map(\.position))
    }

    /// Returns `true` for the same mesh; otherwise, `false`.
    ///
    /// Two that were read separately are never equal.
    public static func == (first: ModelMesh, second: ModelMesh) -> Bool { first === second }
}

/// A model in its place in the map.
public struct PlacedModel: Equatable, Sendable {
    /// The model.
    public let mesh: ModelMesh

    /// Where the model's origin is.
    public let origin: MapPoint

    /// The model's directions in the map: forward, left and up, each as long as the model is enlarged.
    public let axes: [SIMD3<Double>]

    /// Places a model.
    ///
    /// - Parameters:
    ///   - mesh: The model.
    ///   - origin: Where its origin is.
    ///   - angles: How it is turned.
    ///   - scale: How much it is enlarged.
    public init(mesh: ModelMesh, origin: MapPoint, angles: EntityAngles = .zero, scale: Double = 1) {
        self.mesh = mesh
        self.origin = origin
        axes = angles.axes.map { $0 * scale }
    }

    /// Returns where a point of the model is in the map.
    ///
    /// - Parameter point: The point in the model's space.
    /// - Returns: The place.
    public func place(_ point: SIMD3<Double>) -> MapPoint { origin + turn(point) }

    /// Returns a direction of the model in the map, one unit long.
    ///
    /// - Parameter direction: The direction in the model's space.
    /// - Returns: The direction.
    public func turned(_ direction: SIMD3<Double>) -> SIMD3<Double> { turn(direction).unit ?? [0, 0, 1] }

    /// The box around the model in the map.
    public var box: MapBox { mesh.box.isEmpty ? .empty : MapBox(containing: mesh.box.corners.map(place)) }

    /// Turns and enlarges a vector.
    ///
    /// - Parameter vector: The vector in the model's space.
    /// - Returns: The vector in the map's.
    private func turn(_ vector: SIMD3<Double>) -> SIMD3<Double> {
        axes[0] * vector.x + axes[1] * vector.y + axes[2] * vector.z
    }
}
