// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantEntities
public import RadiantFileSystem
import RadiantFoundation
public import RadiantGeometry
public import RadiantImages
public import RadiantMap

/// How each entity of an open game is shown: its box, colour, model and direction.
///
/// Models are read once and shared. ``loadModels(of:)`` reads those a map needs; an entity whose model isn't there yet
/// is shown as its box.
///
/// ```swift
/// var looks = EntityLooks(profile: profile, catalog: catalog, files: files)
/// await looks.loadModels(of: document)
/// let look = looks.look(of: entity)
/// ```
public struct EntityLooks: Sendable {
    /// The box of an entity that no description knows.
    static let unknownBox = MapBox(minimum: [-8, -8, -8], maximum: [8, 8, 8])

    /// The smallest box, so that a flat model can still be clicked.
    private static let smallestSize = 4.0

    /// The game's kinds of entities.
    public let catalog: EntityCatalog

    /// Reads the models.
    private let loader: EntityModelLoader

    /// The models that were read, with `nil` for one that is missing or damaged.
    private var meshes: [EntityModelKey: ModelMesh?] = [:]

    /// The pictures that models bring along, by the names their surfaces give.
    private(set) var pictures: [String: RGBAImage] = [:]

    /// Why models couldn't be read, by path.
    public private(set) var problems: [String: String] = [:]

    /// Creates the looks of a game's entities.
    ///
    /// - Parameters:
    ///   - profile: The game's profile.
    ///   - catalog: The game's kinds of entities.
    ///   - files: The game's files.
    public init(profile: GameProfile, catalog: EntityCatalog, files: GameFiles) {
        self.catalog = catalog
        loader = EntityModelLoader(profile: profile, files: files)
    }

    /// Reads the models that a map's entities show and that weren't read before.
    ///
    /// - Parameter entities: The map's entities, or those that changed.
    /// - Returns: `true` if there is any new model.
    @concurrent
    @discardableResult
    public mutating func loadModels(of entities: some Sequence<MapDocument.Entity> & Sendable) async -> Bool {
        var wanted: Set<EntityModelKey> = []
        for entity in entities where entity.primitives.isEmpty {
            if let key = model(of: entity)?.key, meshes[key] == nil { wanted.insert(key) }
        }
        let keys = wanted.sorted { ($0.path, $0.skin) < ($1.path, $1.skin) }
        let loader = loader
        let models = await ParallelStage.map(keys, isParallel: true) { key in
            Result { () throws(MalformedDataError) in try loader.model(key) }
        }
        for (key, result) in zip(keys, models) {
            switch result {
            case .success(let model):
                meshes[key] = .some(model?.mesh)
                pictures.merge(model?.pictures ?? [:]) { old, _ in old }
                if model == nil { problems[key.path] = "The game has no such model" }
            case .failure(let error):
                meshes[key] = .some(nil)
                problems[key.path] = "\(error)"
            }
        }
        return models.contains { (try? $0.get()) != nil }
    }

    /// Returns the model that an entity should show and that the game doesn't have, or can't read.
    ///
    /// - Parameter entity: The entity, whose model ``loadModels(of:)`` has looked for.
    /// - Returns: The model as the map or the game's description names it, or `nil` when nothing is wrong.
    public func missingModel(of entity: MapDocument.Entity) -> String? {
        guard entity.primitives.isEmpty, let key = model(of: entity)?.key, let mesh = meshes[key], mesh == nil else {
            return nil
        }
        return entity.value(forKey: "model") ?? key.path
    }

    /// Returns a picture that a model brings along.
    ///
    /// - Parameter name: The name its surface gives.
    /// - Returns: The picture, or `nil` when no model has it.
    public func picture(named name: String) -> GameTexture? {
        pictures[name].map { GameTexture(name: name, image: $0, source: name) }
    }

    /// Returns how an entity without brushes is shown.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The look, in the map's space.
    public func look(of entity: MapDocument.Entity) -> EntityLook {
        let origin = entity.origin ?? .zero
        let angles = EntityAngles(of: entity)
        var look = EntityLook(box: box(of: entity).moved(by: origin), direction: angles?.axes.first)
        if let (key, isOwn) = model(of: entity), let mesh = meshes[key] ?? nil {
            let placed = PlacedModel(
                mesh: mesh, origin: origin, angles: angles ?? .zero, scale: loader.scale(of: entity))
            look.model = placed
            // A model the map chose is all there is to see, while a class's box says how much room it takes.
            if isOwn { look.box = Self.enlarged(placed.box) }
        }
        look.isLight = look.model == nil && Self.isLight(entity)
        return look
    }

    /// Returns the names of the models that a map can place, as maps write them, or none when the game has no entity
    /// for that.
    @concurrent
    public func modelNames() async -> [String] { catalog.modelClass == nil ? [] : loader.names }

    /// Returns how an entity would look, with its model read for it alone.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The look.
    @concurrent
    public func preview(of entity: MapDocument.Entity) async -> (look: EntityLook, pictures: [String: RGBAImage]) {
        var copy = self
        await copy.loadModels(of: [entity])
        return (copy.look(of: entity), copy.pictures)
    }

    /// Returns how an entity is shown before the game's descriptions are there: as a box at its origin.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The look.
    public static func plainLook(of entity: MapDocument.Entity) -> EntityLook {
        EntityLook(box: unknownBox.moved(by: entity.origin ?? .zero), isLight: isLight(entity))
    }

    /// Returns the colour an entity's box and lines are drawn in, or `nil` for the world and for plain groups.
    ///
    /// A light has the colour of its light.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: Red, green and blue from 0 to 1.
    public func color(of entity: MapDocument.Entity) -> SIMD3<Float>? {
        if entity.isContainer || entity.className == "worldspawn" { return nil }
        if Self.isLight(entity) { return Self.lightColor(of: entity) }
        return catalog[entity.className]?.color ?? [0.8, 0.45, 0.85]
    }

    /// Returns `true` if a file is a model the game's entities can show; otherwise, `false`.
    ///
    /// - Parameter name: The file's name.
    /// - Returns: `true` for a model.
    func isModel(_ name: String) -> Bool { loader.path(of: name) != nil }

    /// Returns the box of an entity's class around its origin.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The box.
    private func box(of entity: MapDocument.Entity) -> MapBox {
        guard case .point(let bounds)? = catalog[entity.className]?.shape else { return Self.unknownBox }
        let box = MapBox(minimum: SIMD3<Double>(bounds.minimum), maximum: SIMD3<Double>(bounds.maximum))
        return box.isEmpty ? Self.unknownBox : Self.enlarged(box)
    }

    /// Returns the model an entity shows.
    ///
    /// The entity's own `model` key comes first, then what its description names, then the TIKI file that describes it.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The model, and whether the map chose it, or `nil` for none.
    private func model(of entity: MapDocument.Entity) -> (key: EntityModelKey, isOwn: Bool)? {
        if let name = entity.value(forKey: "model"), let path = loader.path(of: name) {
            return (EntityModelKey(path: path, skin: 0), true)
        }
        guard let kind = catalog[entity.className] else { return nil }
        let flags = entity.value(forKey: "spawnflags").map { Int64($0) ?? Int64($0.integerPrefix) } ?? 0
        if let model = kind.model(spawnFlags: UInt32(truncatingIfNeeded: flags)), let path = loader.path(of: model.path)
        {
            return (EntityModelKey(path: path, skin: model.skin), false)
        }
        return loader.path(of: kind.source).map { (EntityModelKey(path: $0, skin: 0), false) }
    }

    /// Returns `true` for a light; otherwise, `false`.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: `true` if its class is `light` or begins with `light_`.
    private static func isLight(_ entity: MapDocument.Entity) -> Bool {
        let name = entity.className.lowercasedASCII
        return name == "light" || name.hasPrefix("light_")
    }

    /// Returns the colour of a light, as bright as it can be.
    ///
    /// - Parameter entity: The light.
    /// - Returns: The colour, which is a warm white when the light names none.
    private static func lightColor(of entity: MapDocument.Entity) -> SIMD3<Float> {
        let words = entity.value(forKey: "_color")?.split(whereSeparator: \.isWhitespace) ?? []
        let parts = words.compactMap { Float($0) }.filter(\.isFinite)
        guard parts.count == 3, let most = parts.max(), most > 0 else { return [1, 0.94, 0.76] }
        return SIMD3(parts).clamped(lowerBound: .zero, upperBound: SIMD3(repeating: most)) / most
    }

    /// Returns a box that is at least ``smallestSize`` wide in every direction.
    ///
    /// - Parameter box: The box.
    /// - Returns: The box, or a larger one with the same middle.
    private static func enlarged(_ box: MapBox) -> MapBox {
        guard !box.isEmpty else { return unknownBox }
        let half = pointwiseMax(box.size, SIMD3(repeating: smallestSize)) / 2
        return MapBox(minimum: box.center - half, maximum: box.center + half)
    }
}
