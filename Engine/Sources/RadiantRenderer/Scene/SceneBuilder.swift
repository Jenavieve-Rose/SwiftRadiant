// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
public import RadiantGeometry
public import RadiantMap

/// Turns a map's shapes into what the GPU draws, away from the main thread.
///
/// It decides where each object lies in the buffers and says only what has to be written, so that an edit costs as much
/// as the objects it changes.
///
/// ```swift
/// let builder = SceneBuilder { face in profile.opacity(of: face) }
/// renderer.apply(await builder.update(shapes, change: change))
/// ```
public actor SceneBuilder {
    /// Where an object lies in the buffers.
    private struct Placement {
        /// The object's position in the state buffer.
        let slot: Int

        /// Its corners.
        let vertices: Range<Int>

        /// Its lines.
        let lines: Range<Int>

        /// Its triangles by material, counted from its first corner.
        let parts: [ObjectMesh.Part]

        /// Its solid triangles.
        var solid = 0..<0

        /// Its triangles with holes.
        var cutOut = 0..<0

        /// Its triangles that can be seen through.
        var seeThrough: [SeeThroughPart] = []
    }

    /// Returns how opaque a face is from its own flags.
    private let opacity: @Sendable (MapDocument.Face) -> Float

    /// The objects.
    private var placements: [MapDocument.ObjectID: Placement] = [:]

    /// The materials.
    private var materials = MaterialNames()

    /// How each material lets see through it.
    ///
    /// A material that isn't here is solid.
    private var kinds: [UInt32: MaterialKind] = [:]

    /// The free space in the state buffer.
    private var slotSpace = RangeAllocator()

    /// The free space among the corners.
    private var vertexSpace = RangeAllocator()

    /// The free space among the solid triangles.
    private var solidSpace = RangeAllocator()

    /// The free space among the triangles with holes.
    private var cutOutSpace = RangeAllocator()

    /// The free space among the lines.
    private var lineSpace = RangeAllocator()

    /// Creates a builder for an empty scene.
    ///
    /// - Parameter opacity: Returns how opaque a face is from its own flags, from 0 to 1.
    public init(opacity: @escaping @Sendable (MapDocument.Face) -> Float = { _ in 1 }) {
        self.opacity = opacity
    }

    /// Follows the shapes to another version of the map.
    ///
    /// - Parameters:
    ///   - shapes: The shapes.
    ///   - change: What changed since the last call.
    /// - Returns: What to write to the GPU.
    public func update(_ shapes: MapShapes, change: MapShapes.Change) async -> SceneUpdate {
        let oldMaterialCount = materials.count
        let changed = change.changed.compactMap { shapes[$0] }
        // Names are looked up here, as brushes share them and all cores reading them would wait for each other.
        let paints = changed.map { shape -> [ObjectMesh.Paint] in
            if let patch = shape.patch {
                return [ObjectMesh.Paint(material: materials.insert(patch.texture), opacity: 1)]
            }
            for case let texture? in shape.model?.mesh.surfaces.map(\.texture) ?? [] { _ = materials.insert(texture) }
            return shape.faces.map {
                ObjectMesh.Paint(material: materials.insert($0.texture), opacity: opacity($0))
            }
        }
        let slots = changed.map { placements[$0.id]?.slot ?? slotSpace.allocate(1).lowerBound }
        let names = materials
        let ranges = ParallelStage.ranges(count: changed.count, size: 64)
        let meshes = ParallelStage.mapNow(ranges, isParallel: true) { range in
            range.map { index in
                ObjectMesh(
                    changed[index], slot: UInt32(slots[index]), paints: paints[index], material: { names[$0] })
            }
        }.flatMap(\.self)

        var update = SceneUpdate()
        for id in change.removed {
            guard let placement = placements.removeValue(forKey: id) else { continue }
            clear(placement, in: &update)
            slotSpace.free(placement.slot..<(placement.slot + 1))
        }
        for (index, shape) in changed.enumerated() {
            if let old = placements[shape.id] { clear(old, in: &update) }
            placements[shape.id] = place(meshes[index], slot: slots[index], in: &update)
        }
        update.newTextures = Array(materials.names.dropFirst(oldMaterialCount - MaterialNames.reservedCount))
        finish(&update)
        return update
    }

    /// Says how some textures let see through them, which is known once they are loaded.
    ///
    /// - Parameter kinds: The kinds by the textures' names.
    /// - Returns: What to write to the GPU.
    public func setKinds(_ kinds: [String: MaterialKind]) -> SceneUpdate {
        var changed: Set<UInt32> = []
        for (name, kind) in kinds {
            let material = materials.insert(name)
            guard self.kinds[material, default: .solid] != kind else { continue }
            self.kinds[material] = kind
            changed.insert(material)
        }
        var update = SceneUpdate()
        for (id, placement) in placements where placement.parts.contains(where: { changed.contains($0.material) }) {
            var moved = placement
            freeTriangles(of: placement, in: &update)
            placeTriangles(of: &moved, in: &update)
            placements[id] = moved
        }
        finish(&update)
        return update
    }

    /// Fills in what an update says about the whole scene.
    ///
    /// - Parameter update: The update.
    private func finish(_ update: inout SceneUpdate) {
        update.counts = SceneCounts(solid: solidSpace.end, cutOut: cutOutSpace.end, lines: lineSpace.end)
        update.slots = placements.mapValues(\.slot)
        update.slotCount = slotSpace.end
        update.materialCount = materials.count
        update.seeThrough = placements.values.flatMap(\.seeThrough).sorted { $0.slot < $1.slot }
    }

    /// Gives an object's mesh its place.
    ///
    /// - Parameters:
    ///   - mesh: The mesh.
    ///   - slot: The object's slot.
    ///   - update: What to write.
    /// - Returns: The place.
    private func place(_ mesh: ObjectMesh, slot: Int, in update: inout SceneUpdate) -> Placement {
        var placement = Placement(
            slot: slot, vertices: vertexSpace.allocate(mesh.vertices.count),
            lines: lineSpace.allocate(mesh.lines.count), parts: mesh.parts)
        update.vertices.write(mesh.vertices, at: placement.vertices.lowerBound)
        update.lines.write(mesh.lines, at: placement.lines.lowerBound)
        placeTriangles(of: &placement, in: &update)
        return placement
    }

    /// Gives an object's triangles their place, by how their materials let see through them.
    ///
    /// - Parameters:
    ///   - placement: The object.
    ///   - update: What to write.
    private func placeTriangles(of placement: inout Placement, in update: inout SceneUpdate) {
        var (solid, cutOut): ([UInt32], [UInt32]) = ([], [])
        placement.seeThrough = []
        let first = UInt32(placement.vertices.lowerBound)
        for part in placement.parts {
            let indices = part.indices.map { $0 + first }
            let kind = kinds[part.material, default: .solid]
            switch kind {
            case .solid where part.opacity >= 1: solid += indices
            case .cutOut where part.opacity >= 1: cutOut += indices
            default:
                placement.seeThrough.append(
                    SeeThroughPart(
                        slot: placement.slot, center: part.center, isHelper: kind == .helper, indices: indices))
            }
        }
        placement.solid = solidSpace.allocate(solid.count)
        placement.cutOut = cutOutSpace.allocate(cutOut.count)
        update.solid.write(solid, at: placement.solid.lowerBound)
        update.cutOut.write(cutOut, at: placement.cutOut.lowerBound)
    }

    /// Takes an object out of the buffers.
    ///
    /// - Parameters:
    ///   - placement: The object.
    ///   - update: What to write.
    private func clear(_ placement: Placement, in update: inout SceneUpdate) {
        vertexSpace.free(placement.vertices)
        lineSpace.free(placement.lines)
        update.lines.write(repeatElement(.none, count: placement.lines.count), at: placement.lines.lowerBound)
        freeTriangles(of: placement, in: &update)
    }

    /// Takes an object's triangles out of the buffers.
    ///
    /// Triangles whose corners are all one point draw nothing, so the space can stay in the middle of the buffer.
    ///
    /// - Parameters:
    ///   - placement: The object.
    ///   - update: What to write.
    private func freeTriangles(of placement: Placement, in update: inout SceneUpdate) {
        solidSpace.free(placement.solid)
        cutOutSpace.free(placement.cutOut)
        update.solid.write(repeatElement(0, count: placement.solid.count), at: placement.solid.lowerBound)
        update.cutOut.write(repeatElement(0, count: placement.cutOut.count), at: placement.cutOut.lowerBound)
    }
}
