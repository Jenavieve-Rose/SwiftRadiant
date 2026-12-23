// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: InsertMD3Model, id's q3map/misc_model.c, as Ritual's compiler bakes TIKI models, but for the choice of
// shader, which is the game's
public import RadiantFoundation

extension StillModel {
    /// Poses a loaded TIKI model in the first frame of its `idle` animation, or of its first one.
    ///
    /// The `.tik` file's origin and scale are applied. Each surface takes the first shader of the last
    /// `surface` line that names it and gives shaders, as in the game (a map compile takes the first such line);
    /// surfaces flagged `nodraw` are left out. A model with no animation gives no surfaces.
    ///
    /// - Parameter tiki: The model.
    /// - Throws: ``MalformedDataError`` when a vertex comes out infinite or not a number.
    public init(tiki: TikiModel) throws(MalformedDataError) {
        let index = tiki.animationIndex(named: "idle") ?? 0
        var surfaces: [Surface] = []
        if tiki.animations.indices.contains(index) {
            switch tiki.animations[index].frames {
            case .vertex(let mesh): surfaces = Self.surfaces(of: mesh, in: tiki)
            case .skeletal(let animation): surfaces = Self.surfaces(posedBy: animation, in: tiki)
            }
        }
        try self.init(checking: surfaces, file: tiki.name)
    }

    /// The first frame of a vertex-animated mesh.
    private static func surfaces(of mesh: TANModel, in tiki: TikiModel) -> [Surface] {
        guard !mesh.frames.isEmpty else { return [] }
        return mesh.surfaces.compactMap { surface in
            guard isDrawn(surface.name, in: tiki.definition) else { return nil }
            let positions = mesh.positions(of: surface, frame: 0)
            let vertices = (0..<surface.vertexCount).map { index in
                Vertex(
                    position: placed(positions[index], in: tiki.definition),
                    normal: unit(TANModel.decodedNormal(surface.packedNormals[index])),
                    textureCoordinate: surface.textureCoordinates[index])
            }
            return made(surface.name, vertices: vertices, indexes: surface.indexes, in: tiki.definition)
        }
    }

    /// A skeletal mesh in the first frame of an animation, with normals worked out from its triangles.
    ///
    /// The files' own normals aren't used: turned with their bones, as the reference does, a third of them point away
    /// from their triangles (`Docs/BUGS.md`).
    private static func surfaces(posedBy animation: SkeletalAnimation, in tiki: TikiModel) -> [Surface] {
        guard let skeleton = tiki.skeleton, let frame = animation.frames.first else { return [] }
        let pose = skeleton.composed(frame.bones)
        return skeleton.surfaces.compactMap { surface in
            guard isDrawn(surface.name, in: tiki.definition) else { return nil }
            let positions = skeleton.skinnedPositions(of: surface, in: pose)
            let vertices = zip(surface.vertices, positions).map { vertex, position in
                Vertex(
                    position: placed(position, in: tiki.definition), normal: SIMD3(0, 0, 1),
                    textureCoordinate: vertex.textureCoordinates)
            }
            var made = made(surface.name, vertices: vertices, indexes: surface.indexes, in: tiki.definition)
            smoothNormals(of: &made)
            return made
        }
    }

    /// Gives each corner the middle direction of the triangles around its place, the larger ones counting for more.
    ///
    /// Corners in one place share a normal, so that the seam between two parts of the skin can't be seen.
    ///
    /// - Parameter surface: The surface, whose corners must all be there.
    private static func smoothNormals(of surface: inout Surface) {
        var sums: [SIMD3<Float>: SIMD3<Float>] = [:]
        for start in stride(from: 0, to: surface.indices.count - 2, by: 3) {
            let corners = (0..<3).map { surface.vertices[Int(surface.indices[start + $0])].position }
            let (a, b) = (corners[1] - corners[0], corners[2] - corners[0])
            let cross = SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
            for corner in corners { sums[corner, default: .zero] += cross }
        }
        for index in surface.vertices.indices {
            surface.vertices[index].normal = unit(sums[surface.vertices[index].position] ?? .zero)
        }
    }

    /// Makes a surface with its skin and its triangles turned.
    private static func made(
        _ name: String, vertices: [Vertex], indexes: [Int32], in definition: TikiModelDefinition
    ) -> Surface {
        let line = definition.surfaces.last { $0.matches(surface: name) && !$0.shaders.isEmpty }
        let skin = line?.shaders.first.map { Skin.file($0) } ?? .none
        return Surface(
            name: name, vertices: vertices, indices: reversed(indexes.map { UInt32(truncatingIfNeeded: $0) }),
            skin: skin)
    }

    /// A position moved by the `.tik` origin, then scaled.
    private static func placed(_ position: Vector3, in definition: TikiModelDefinition) -> SIMD3<Float> {
        (position + definition.origin) * (definition.scale > 0 ? definition.scale : 1)
    }

    /// Whether the `surface` lines leave a surface drawn, later lines changing earlier ones.
    private static func isDrawn(_ surface: String, in definition: TikiModelDefinition) -> Bool {
        var flags: TikiSurfaceFlags = []
        for line in definition.surfaces where line.matches(surface: surface) {
            flags.formUnion(line.setFlags)
            flags.subtract(line.clearFlags)
        }
        return !flags.contains(.noDraw)
    }
}
