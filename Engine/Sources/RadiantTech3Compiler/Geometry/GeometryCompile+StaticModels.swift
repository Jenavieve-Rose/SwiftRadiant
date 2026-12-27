// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: AddTriangleModels and InsertMD3Model, id's q3map/misc_model.c, as Ritual's compiler bakes TIKI models

import RadiantFoundation
import RadiantMap
import RadiantModels

extension GeometryCompile {
    /// The surfaces of every static model the world bakes in, in entity order (`AddTriangleModels`).
    ///
    /// An entity bakes when its class is `misc_model`, in any case, or when its `make_static` key reads as a
    /// number other than 0 (`atoi`: " 3x" bakes, "yes" does not), whatever its class: Ritual's compiler, run on
    /// hand-made maps one key at a time, bears each rule out; the entity stays in the entity lump. One without
    /// a `model` key, or whose model is not a `.tik` file, is passed over with a warning, as Ritual's is.
    ///
    /// - Returns: One triangle soup for each mesh surface of each baked model.
    /// - Throws: ``MapCompileError`` when a model's `.tik` file can't be read or the model is skeletal, both of
    ///   which stop Ritual's compile.
    mutating func staticModelSurfaces() throws(MapCompileError) -> [DrawSurface] {
        guard let reader = shaders.source.files else { return [] }
        var table = shaders
        var surfaces: [DrawSurface] = []
        for entity in entities.dropFirst() where Self.bakes(entity) {
            let name = entity.value(forKey: "model")
            guard !name.isEmpty, name.lowercased().contains(".tik") else {
                messages.append(
                    CompileMessage(
                        "A static model has no .tik file in its model key. It is left out.", entity: entity.sourceIndex)
                )
                continue
            }
            let model: TikiModel
            do { model = try staticModel(name, reader: reader) } catch {
                throw .broken(error, entity: entity.sourceIndex)
            }
            surfaces += modelSurfaces(entity, model: model, table: &table)
        }
        shaders = table
        return surfaces
    }

    /// Whether an entity is a static model to bake.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: Whether it bakes.
    static func bakes(_ entity: GeometryEntity) -> Bool {
        entity.value(forKey: "classname").lowercased() == "misc_model"
            || entity.value(forKey: "make_static").integerPrefix != 0
    }

    /// Loads a static model's `.tik` file and its mesh.
    ///
    /// - Parameters:
    ///   - name: The `model` key, under `models/`.
    ///   - reader: Reads a game file.
    /// - Returns: The model.
    /// - Throws: ``MalformedDataError`` when the file can't be read or its first animation is not a mesh.
    private func staticModel(_ name: String, reader: @Sendable (String) -> [UInt8]?) throws(MalformedDataError)
        -> TikiModel
    {
        let path = name.lowercased().hasPrefix("models/") ? name : "models/" + name
        guard let model = TikiModel(named: path, reader: { reader($0) }) else {
            throw MalformedDataError(file: file, section: "entities", offset: 0, reason: "Error opening \(path)")
        }
        guard !model.isSkeletal, case .vertex = model.animations.first?.frames else {
            throw MalformedDataError(
                file: file, section: "entities", offset: 0, reason: "Skeleton model \(path) made static")
        }
        return model
    }

    /// The soups of one baked model: frame 0 of its first animation, one per mesh surface.
    ///
    /// - Parameters:
    ///   - entity: The entity.
    ///   - model: The model, its first animation a mesh.
    ///   - table: The shader table, added to.
    /// - Returns: The surfaces.
    private func modelSurfaces(_ entity: GeometryEntity, model: TikiModel, table: inout ShaderTable) -> [DrawSurface] {
        guard case .vertex(let mesh) = model.animations.first?.frames, let frame = mesh.frames.first else { return [] }
        let scaleKey = entity.value(forKey: "scale")
        let entityScale = scaleKey.isEmpty ? 1 : scaleKey.floatPrefix
        let angles =
            entity.value(forKey: "angles").isEmpty
            ? Vec3(0, entity.value(forKey: "angle").floatPrefix, 0) : entity.vector(forKey: "angles")
        let placement = StaticModelPlacement(
            origin: entity.vector(forKey: "origin"), angles: angles, scale: model.definition.scale * entityScale)
        return mesh.surfaces.map { surface in
            let shader = table.index(for: Self.shaderName(of: surface.name, in: model.definition))
            return DrawSurface(
                kind: .model(indexes: surface.indexes.map(Int.init)), shader: shader,
                verts: placement.vertices(of: surface, frame: frame, modelOrigin: model.definition.origin))
        }
    }

    /// The shader a mesh surface bakes with: the first shader of the first `surface` line that names the surface
    /// and gives shaders, or none.
    ///
    /// Ritual's compiler passes over a line with no shaders, such as `surface all flags nodraw`, and bakes such
    /// a surface all the same; with no line, the surface's shader is the empty name.
    ///
    /// - Parameters:
    ///   - surface: The mesh surface's name.
    ///   - definition: The model's `.tik` file.
    /// - Returns: The shader's name.
    static func shaderName(of surface: String, in definition: TikiModelDefinition) -> String {
        definition.surfaces.first { $0.matches(surface: surface) && !$0.shaders.isEmpty }?.shaders.first ?? ""
    }
}
