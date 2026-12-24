// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import RadiantEditor
import RadiantEntities
import RadiantFileSystem
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantRenderer

/// How an entity or a model looks in the browser.
enum ItemThumbnail: Sendable {
    /// Its model.
    case picture(CGImage)

    /// Brushes, of which the entity is made.
    case brushes

    /// A light.
    case light

    /// Nothing but its box.
    case box

    /// A sound, which has no look of its own.
    case sound
}

/// Entities and models that can be added to the map.
extension MapScene {
    /// Returns the class of an entity, or of the entity that shows a model or plays a sound.
    ///
    /// - Parameter item: The entity, the model or the sound.
    /// - Returns: The class, or `nil` when the game's files don't have it.
    func kind(of item: BrowserItem) -> EntityClass? {
        switch item {
        case .entity(let name): looks?.catalog[name]
        case .model: looks?.catalog.modelClass
        case .sound: session.profile.sounds.speaker.flatMap { looks?.catalog[$0] }
        }
    }

    /// Returns the small picture of an entity or a model, which is made only once.
    ///
    /// - Parameter item: The entity, the model or the sound.
    /// - Returns: The picture, or `nil` before the game's files are read.
    func thumbnail(of item: BrowserItem) async -> ItemThumbnail? {
        if case .sound = item { return .sound }
        let name = "\(item)"
        if let known = itemThumbnails[name] { return known }
        guard let looks, let assets, let kind = kind(of: item) else { return nil }
        let made = await Self.thumbnail(of: kind, model: item.model, looks: looks, assets: assets)
        itemThumbnails[name] = made
        return made
    }

    /// Makes the small picture of an entity, away from the main actor.
    ///
    /// - Parameters:
    ///   - kind: The entity's class.
    ///   - model: The model it shows, or `nil` for its own.
    ///   - looks: How the game's entities look.
    ///   - assets: The game's textures.
    /// - Returns: The picture.
    @concurrent
    nonisolated static func thumbnail(
        of kind: EntityClass, model: String?, looks: EntityLooks, assets: GameAssets
    ) async -> ItemThumbnail {
        if kind.shape == .brush { return .brushes }
        let (look, pictures) = await looks.preview(of: MapDocument.Entity(pairs: kind.firstPairs(model: model)))
        guard let mesh = look.model?.mesh else { return look.isLight ? .light : .box }
        var skins: [String: ModelPicture.Skin] = [:]
        for name in Set(mesh.surfaces.compactMap(\.texture)) {
            if let texture = await assets.textures([name]).first.flatMap(\.self) {
                switch texture.transparency {
                case .none: skins[name] = ModelPicture.Skin(image: texture.image)
                case .holes: skins[name] = ModelPicture.Skin(image: texture.image, hasHoles: true)
                case .blended(let opacity): skins[name] = ModelPicture.Skin(image: texture.image, opacity: opacity)
                }
            } else if let image = pictures[name] {
                skins[name] = ModelPicture.Skin(image: image)
            }
        }
        guard let drawn = ModelPicture.draw(mesh, size: TextureThumbnail.size, skin: { skins[$0] }),
            let image = CGImage.make(from: drawn, keepsAlpha: true)
        else { return .box }
        return .picture(image)
    }

    /// Lists a game's sounds for the browser, away from the main actor.
    ///
    /// - Parameters:
    ///   - profile: The game.
    ///   - files: Its files.
    /// - Returns: The sounds.
    @concurrent
    nonisolated static func sounds(of profile: GameProfile, in files: GameFiles) async -> BrowserCatalog {
        BrowserCatalog(files: profile.sounds.names(in: files))
    }

    /// Adds an entity, a model or a speaker with a sound to the map.
    ///
    /// - Parameters:
    ///   - item: The entity, which isn't made of brushes, the model or the sound.
    ///   - place: Where it goes.
    ///   - normal: The direction that the wall at the place faces, or `nil` for a place without one.
    ///   - grid: The grid's step.
    func add(_ item: BrowserItem, at place: MapPoint, against normal: SIMD3<Double>? = nil, grid: Int) async {
        guard let looks, let kind = kind(of: item) else { return }
        // A model that no entity of the map has yet has to be read before its size is known.
        let entity = MapDocument.Entity(pairs: kind.firstPairs(model: item.model))
        let box = await looks.preview(of: entity).look.box
        var keys: [MapDocument.Pair] = []
        if case .sound(let name) = item {
            keys = [.init(key: SoundSource.key, value: session.profile.sounds.value(for: name))]
        }
        tools.addEntity(kind, at: place, against: normal, box: box, grid: grid, model: item.model, keys: keys)
    }
}

extension BrowserItem {
    /// The model's name, or `nil` for an entity or a sound.
    var model: String? { if case .model(let name) = self { name } else { nil } }
}
