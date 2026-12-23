// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGeometry
import RadiantMap

/// The triangles and lines of one object, before they get their place in the scene's buffers.
struct ObjectMesh: Sendable {
    /// What a face is painted with.
    struct Paint: Sendable {
        /// The material's number.
        let material: UInt32

        /// How much it hides, from 0 to 1.
        let opacity: Float
    }

    /// Triangles with one material and one opacity.
    struct Part: Sendable {
        /// The material's position in the material buffer.
        let material: UInt32

        /// The opacity from 0 to 1.
        let opacity: Float

        /// The corners, three for each triangle, counted from the object's first.
        var indices: [UInt32]

        /// The middle of the part, which decides when it is drawn if it can be seen through.
        let center: SIMD3<Float>
    }

    /// The corners.
    var vertices: [SceneVertex] = []

    /// The triangles by material.
    var parts: [Part] = []

    /// The edges.
    var lines: [SceneLine] = []

    /// Makes an object's triangles and lines.
    ///
    /// - Parameters:
    ///   - shape: The object's shape.
    ///   - slot: The object's position in the state buffer.
    ///   - paints: What each face of a brush is painted with, or the one paint of a patch.
    ///   - material: Returns a texture's material.
    init(
        _ shape: MapShapes.Shape, slot: UInt32, paints: [Paint], material: (String) -> UInt32
    ) {
        switch shape.outline {
        case .brush(let brush):
            for face in brush.faces {
                let paint = paints[face.index]
                add(face, slot: slot, material: paint.material, opacity: paint.opacity)
            }
        case .patch(let patch):
            add(patch, slot: slot, material: paints.first?.material ?? MaterialNames.colorMaterial)
        case .entity(let look):
            add(look, slot: slot, material: material)
        }
    }

    /// Adds a face of a brush, as a fan of triangles around its first corner.
    ///
    /// - Parameters:
    ///   - face: The face.
    ///   - slot: The object's slot.
    ///   - material: The material.
    ///   - opacity: The opacity.
    private mutating func add(_ face: BrushShape.Face, slot: UInt32, material: UInt32, opacity: Float) {
        let first = UInt32(vertices.count)
        let normal = SceneVertex.pack(normal: face.plane.normal, opacity: opacity)
        let object = slot | (face.placement.countsTexels ? SceneVertex.countsTexels : 0)
        for corner in face.corners {
            let place = face.placement.coordinate(at: corner, pictureSize: .one)
            vertices.append(
                SceneVertex(position: corner, texture: place, normal: normal, object: object, material: material))
        }
        let count = UInt32(face.corners.count)
        let indices = (1..<(count - 1)).flatMap { [first, first + $0, first + $0 + 1] }
        let center = face.corners.reduce(.zero, +) / Double(count)
        parts.append(Part(material: material, opacity: opacity, indices: indices, center: SIMD3<Float>(center)))
        for (index, corner) in face.corners.enumerated() {
            let next = face.corners[(index + 1) % face.corners.count]
            // Each edge belongs to two faces, which run along it in opposite directions. Only one draws it.
            if Self.runsForward(next - corner) { lines.append(SceneLine(corner, next, object: slot)) }
        }
    }

    /// Returns `true` for one of the two directions along an edge; otherwise, `false`.
    ///
    /// - Parameter edge: The edge from one end to the other.
    /// - Returns: `true` if its first part that isn't 0 is positive.
    private static func runsForward(_ edge: SIMD3<Double>) -> Bool {
        for axis in 0..<3 where abs(edge[axis]) > 0.01 { return edge[axis] > 0 }
        return false
    }

    /// Adds a patch, with the lines of its grid.
    ///
    /// - Parameters:
    ///   - patch: The patch.
    ///   - slot: The object's slot.
    ///   - material: The material.
    private mutating func add(_ patch: PatchShape, slot: UInt32, material: UInt32) {
        guard !patch.vertices.isEmpty else { return }
        vertices = patch.vertices.map { vertex in
            SceneVertex(
                position: vertex.position, texture: vertex.textureCoordinate,
                normal: SceneVertex.pack(normal: vertex.normal, opacity: 1), object: slot, material: material)
        }
        // A patch is drawn from both sides, so that one that faces the wrong way can be found.
        let front = patch.triangles.map { UInt32($0) }
        parts = [
            Part(
                material: material, opacity: 1, indices: front + front.reversed(),
                center: SIMD3<Float>(patch.box.center))
        ]
        for row in 0..<patch.height {
            for column in 0..<patch.width {
                let index = row * patch.width + column
                let corner = patch.vertices[index].position
                if column + 1 < patch.width {
                    lines.append(SceneLine(corner, patch.vertices[index + 1].position, object: slot))
                }
                if row + 1 < patch.height {
                    lines.append(SceneLine(corner, patch.vertices[index + patch.width].position, object: slot))
                }
            }
        }
    }
}
