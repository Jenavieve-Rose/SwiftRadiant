// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGeometry
import RadiantMap
import simd

extension ObjectMesh {
    /// How opaque the sides of an entity's box are, so that a room full of boxes can still be seen.
    private static let boxOpacity: Float = 0.14

    /// Adds what stands for an entity: its model or a box in its own colour, the lines of its box, and an arrow the way
    /// it faces.
    ///
    /// - Parameters:
    ///   - look: How the entity is shown.
    ///   - slot: The object's slot.
    ///   - material: Returns a texture's material.
    mutating func add(_ look: EntityLook, slot: UInt32, material: (String) -> UInt32) {
        guard !look.box.isEmpty else { return }
        if look.isLight {
            addLight(in: look.box, slot: slot)
            return
        }
        if let model = look.model, !model.mesh.box.isEmpty {
            add(model, slot: slot, material: material)
        } else {
            addSides(of: look.box, slot: slot)
        }
        let corners = look.box.corners
        for start in 0..<8 {
            for axis in 0..<3 where start & (1 << axis) == 0 {
                lines.append(SceneLine(corners[start], corners[start | 1 << axis], object: slot))
            }
        }
        if let direction = look.direction { addArrow(from: look.box, along: direction, slot: slot) }
    }

    /// Adds a model.
    ///
    /// - Parameters:
    ///   - model: The model in its place.
    ///   - slot: The object's slot.
    ///   - material: Returns a texture's material.
    private mutating func add(_ model: PlacedModel, slot: UInt32, material: (String) -> UInt32) {
        for surface in model.mesh.surfaces {
            let first = UInt32(vertices.count)
            let material = surface.texture.map(material) ?? MaterialNames.colorMaterial
            var box = MapBox.empty
            for vertex in surface.vertices {
                let position = model.place(vertex.position)
                box.insert(position)
                vertices.append(
                    SceneVertex(
                        position: position, texture: vertex.place,
                        normal: SceneVertex.pack(normal: model.turned(vertex.normal), opacity: 1), object: slot,
                        material: material))
            }
            guard !box.isEmpty else { continue }
            parts.append(
                Part(
                    material: material, opacity: 1, indices: surface.indices.map { $0 + first },
                    center: SIMD3<Float>(box.center)))
        }
    }

    /// Adds the six sides of a box in the object's own colour, which the shader edges with lines.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - slot: The object's slot.
    private mutating func addSides(of box: MapBox, slot: UInt32) {
        let corners = box.corners
        var triangles: [[MapPoint]] = []
        for axis in 0..<3 {
            let (across, up) = (1 << ((axis + 1) % 3), 1 << ((axis + 2) % 3))
            for side in 0..<2 {
                let base = side << axis
                let square = side == 1 ? [0, across, across | up, up] : [0, up, across | up, across]
                let points = square.map { corners[base | $0] }
                triangles += [[points[0], points[1], points[2]], [points[0], points[2], points[3]]]
            }
        }
        add(triangles, center: box.center, slot: slot, opacity: Self.boxOpacity)
    }

    /// Adds a light: a double pyramid in its box, with its edges.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - slot: The object's slot.
    private mutating func addLight(in box: MapBox, slot: UInt32) {
        let (center, half) = (box.center, box.size / 2)
        let ring: [MapPoint] = [[1, 0, 0], [0, 1, 0], [-1, 0, 0], [0, -1, 0]].map { center + $0 * half }
        let (top, bottom) = (center + [0, 0, half.z], center - [0, 0, half.z])
        var triangles: [[MapPoint]] = []
        for index in 0..<4 {
            let (corner, next) = (ring[index], ring[(index + 1) % 4])
            triangles += [[corner, next, top], [next, corner, bottom]]
            lines += [(corner, next), (corner, top), (corner, bottom)].map { SceneLine($0.0, $0.1, object: slot) }
        }
        add(triangles, center: center, slot: slot)
    }

    /// Adds triangles in the object's own colour.
    ///
    /// - Parameters:
    ///   - triangles: Three corners each, counter-clockwise from the front.
    ///   - center: The middle of them all.
    ///   - slot: The object's slot.
    ///   - opacity: How opaque they are. Those that can be seen through come in pairs, each a rectangle.
    private mutating func add(_ triangles: [[MapPoint]], center: MapPoint, slot: UInt32, opacity: Float = 1) {
        let first = UInt32(vertices.count)
        // Where the corners of a rectangle's two triangles lie on it.
        let places: [[SIMD2<Double>]] = [[[0, 0], [1, 0], [1, 1]], [[0, 0], [1, 1], [0, 1]]]
        for (index, corners) in triangles.enumerated() {
            let across = simd_cross(corners[1] - corners[0], corners[2] - corners[0])
            let normal = simd_length(across) > 0 ? simd_normalize(across) : [0, 0, 1]
            for (corner, place) in zip(corners, places[index % 2]) {
                vertices.append(
                    SceneVertex(
                        position: corner, texture: place, normal: SceneVertex.pack(normal: normal, opacity: opacity),
                        object: slot, material: MaterialNames.colorMaterial))
            }
        }
        parts.append(
            Part(
                material: MaterialNames.colorMaterial, opacity: opacity, indices: Array(first..<UInt32(vertices.count)),
                center: SIMD3<Float>(center)))
    }

    /// Adds the lines of an arrow from the middle of a box.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - direction: Where it points, one unit long.
    ///   - slot: The object's slot.
    private mutating func addArrow(from box: MapBox, along direction: SIMD3<Double>, slot: UInt32) {
        let length = box.size.max() / 2 + 16
        let tip = box.center + direction * length
        lines.append(SceneLine(box.center, tip, object: slot))
        let upright: SIMD3<Double> = abs(direction.z) < 0.9 ? [0, 0, 1] : [1, 0, 0]
        let across = simd_normalize(simd_cross(direction, upright))
        for side in [across, -across] {
            lines.append(SceneLine(tip, tip - direction * 6 + side * 4, object: slot))
        }
    }
}
