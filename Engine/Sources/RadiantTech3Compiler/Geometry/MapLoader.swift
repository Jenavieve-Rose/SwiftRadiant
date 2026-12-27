// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LoadMapFile, ParseMapEntity, ParsePatch, MoveBrushesToWorld and AdjustBrushesForOrigin, id's
// q3map/map.c and q3map/patch.c

import RadiantFoundation
import RadiantMap

/// Turns a parsed map into the compile's entities, brushes, patches and planes (`LoadMapFile`).
struct MapLoader {
    /// The map's file name, for errors.
    let file: String

    /// The compile's switches.
    let options: GeometryOptions

    /// The planes made so far.
    var planes = PlaneSet()

    /// The shaders used so far.
    var shaders: ShaderTable

    /// The entities kept so far; `func_group` and `group_info` are not kept.
    var entities: [GeometryEntity] = []

    /// What there is to say about the map, in the file's order.
    var messages: [CompileMessage] = []

    /// The place in the file of the entity being loaded.
    private(set) var sourceEntity = 0

    /// Creates a loader.
    ///
    /// - Parameters:
    ///   - file: The map's file name.
    ///   - shaders: The game's shaders.
    ///   - options: The compile's switches.
    init(file: String, shaders: GeometryShaders, options: GeometryOptions) {
        self.file = file
        self.shaders = ShaderTable(source: shaders)
        self.options = options
    }

    /// Loads every entity of the document in order (`LoadMapFile`).
    ///
    /// - Parameter document: The parsed map.
    /// - Throws: ``MalformedDataError`` when the map has no world entity.
    mutating func load(_ document: MapSource) throws(MalformedDataError) {
        guard !document.entities.isEmpty else {
            throw MalformedDataError(file: file, section: "entities", offset: 0, reason: "the map has no entities")
        }
        for (index, source) in document.entities.enumerated() {
            sourceEntity = index
            loadEntity(source)
        }
    }

    /// Loads one entity, moving the primitives of a `func_group` to the world (`ParseMapEntity`).
    ///
    /// - Parameter source: The entity as parsed.
    private mutating func loadEntity(_ source: MapEntity) {
        var entity = GeometryEntity(sourceIndex: sourceEntity)
        entity.pairs = source.pairs.reversed().map {
            MapKeyValue(key: Self.strippingTrailing($0.key), value: Self.strippingTrailing($0.value))
        }
        let number = entities.count
        entities.append(entity)
        for (sourceIndex, primitive) in source.primitives.enumerated() {
            switch primitive {
            case .brush(let brush): loadBrush(brush, entity: number, sourceIndex: sourceIndex)
            case .patch(let patch): loadPatch(patch, entity: number)
            }
        }
        entity = entities.removeLast()
        let classname = entity.value(forKey: "classname")
        if number > 0 && !["func_group", "detail", "group_info"].contains(classname) {
            entity = centredOrigin(of: entity)
        }
        entity.origin = entity.vector(forKey: "origin")
        if entity.origin != .zero { adjustForOrigin(&entity) }
        if classname == "group_info" { return }
        if classname == "detail" { entity.brushes = entity.brushes.map(Self.detailed) }
        if classname == "func_group" || classname == "detail", !entities.isEmpty {
            entities[0].brushes.insert(contentsOf: entity.brushes.reversed(), at: 0)
            entities[0].patches.insert(contentsOf: entity.patches, at: 0)
            return
        }
        entities.append(entity)
    }

    /// The brush made detail, as Ritual's `detail` entities make theirs, unless it is structural.
    ///
    /// `homes2evil.map` has `detail` entities, and `homes2evil.bsp` has no inline models for them: like a
    /// `func_group`, their brushes join the world.
    ///
    /// - Parameter brush: The brush.
    /// - Returns: The brush with `CONTENTS_DETAIL`.
    private static func detailed(_ brush: Brush) -> Brush {
        guard brush.contents & Contents.structural == 0 else { return brush }
        var result = brush
        result.contents |= Contents.detail
        result.isDetail = true
        result.hasDetailSides = true
        return result
    }

    /// Adds a patch to the entity being loaded (`ParsePatch`).
    ///
    /// - Parameters:
    ///   - patch: The patch as parsed.
    ///   - entity: The entity's number.
    private mutating func loadPatch(_ patch: MapPatch, entity: Int) {
        var verts: [DrawVertex] = []
        verts.reserveCapacity(patch.width * patch.height)
        for row in 0..<patch.height {
            for column in 0..<patch.width {
                guard let vertex = patch.vertex(row: row, column: column) else { continue }
                var draw = DrawVertex()
                draw.xyz = Vec3(Float(vertex.position.x), Float(vertex.position.y), Float(vertex.position.z))
                draw.st = SIMD2(Float(vertex.textureCoordinate.x), Float(vertex.textureCoordinate.y))
                verts.append(draw)
            }
        }
        guard verts.count == patch.width * patch.height else { return }
        let shader = shaders.index(for: "textures/" + patch.texture, settings: patch.settings)
        let mesh = Mesh(width: patch.width, height: patch.height, verts: verts)
        entities[entity].patches.insert(MapPatchSurface(mesh: mesh, shader: shader), at: 0)
    }

    /// Moves an entity's brushes and patches so its origin is theirs (`AdjustBrushesForOrigin`).
    ///
    /// A plane's new distance is taken in `double` and stored once as `float`, which Ritual's moved planes match
    /// to the bit. The windings are remade with the bevels' too, as Ritual's are (see
    /// ``Brush/createWindings(planes:includingBevels:)``), unless ``GeometryOptions/fixesRitualBugs`` is on.
    /// Unlike id's code, a moved face keeps the texture it had in the world: its coordinates are still measured
    /// from the world's origin.
    ///
    /// - Parameter entity: The entity.
    private mutating func adjustForOrigin(_ entity: inout GeometryEntity) {
        for brushIndex in entity.brushes.indices {
            for sideIndex in entity.brushes[brushIndex].sides.indices {
                let plane = planes[entity.brushes[brushIndex].sides[sideIndex].plane]
                let distance = Float(Double(plane.distance) - GeometryMath.wideDot(plane.normal, entity.origin))
                entity.brushes[brushIndex].sides[sideIndex].plane = planes.find(
                    normal: plane.normal, distance: distance)
                entity.brushes[brushIndex].sides[sideIndex].textureOrigin = entity.origin
            }
            entity.brushes[brushIndex].createWindings(planes: planes, includingBevels: !options.fixesRitualBugs)
        }
        for patchIndex in entity.patches.indices {
            for vertex in entity.patches[patchIndex].mesh.verts.indices {
                entity.patches[patchIndex].mesh.verts[vertex].xyz -= entity.origin
            }
        }
    }

    /// The text without trailing spaces and control characters (`StripTrailing`).
    ///
    /// - Parameter text: The text.
    /// - Returns: The text without them.
    static func strippingTrailing(_ text: String) -> String {
        var scalars = Substring(text).unicodeScalars
        while let last = scalars.last, last.value <= 32 { scalars.removeLast() }
        return String(scalars)
    }
}
