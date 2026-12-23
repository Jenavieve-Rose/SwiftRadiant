// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantEntities
import RadiantFileSystem
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantMap

/// How the entities of each game look (T3.7).
@Suite("Entity looks")
struct EntityLooksTests {
    /// Pictures and shaders that models name and that are nowhere in the game's files.
    private static let missingPictures: Set<String> = [
        "#model/models/obj/clutter/edenmetal1.tga", "#model/monster/gasyerass2/gasyerass2.tga",
        "#model/tikiglow_blue", "#model/tikiglow_green", "#model/tikiglow_yellow", "#model/tikismall_blue",
        "#model/tikismall_green", "#model/tikismall_yellow",
    ]

    /// Makes an entity.
    ///
    /// - Parameter keys: The keys and their values.
    /// - Returns: The entity.
    private static func entity(_ keys: KeyValuePairs<String, String>) -> MapDocument.Entity {
        MapDocument.Entity(pairs: keys.map { .init(key: $0.key, value: $0.value) })
    }

    @Test("Without any model, an entity is its class's box in its class's colour, and a light has its own")
    func boxes() throws {
        let workspace = try TemporaryWorkspace()
        let folders = GameFolders(
            roots: [workspace.root], games: ["baseq2"], archives: GameProfile.quake2.files.archives)
        let files = try GameFiles(folders: folders)
        let catalog = try EntityCatalog(profile: .quake2, addOn: nil, files: files)
        let looks = EntityLooks(profile: .quake2, catalog: catalog, files: files)
        let start = Self.entity(["classname": "info_player_start", "origin": "100 0 0", "angle": "90"])
        let look = looks.look(of: start)
        #expect(look.box == MapBox(minimum: [84, -16, -24], maximum: [116, 16, 32]))
        #expect((look.direction?.y ?? 0) > 0.999 && !look.isLight && look.model == nil)
        #expect(looks.color(of: start) == catalog["info_player_start"]?.color)
        let light = Self.entity(["classname": "light", "_color": "0.5 0.25 0"])
        #expect(looks.look(of: light).isLight)
        #expect(looks.color(of: light) == [1, 0.5, 0])
        #expect(looks.look(of: Self.entity(["classname": "nobody_knows"])).box == EntityLooks.unknownBox)
        #expect(looks.color(of: Self.entity(["classname": "worldspawn"])) == nil)
    }

    @Test("A model file without a path line shows the mesh beside it", .tags(.retailData))
    func modelsWithoutPath() async throws {
        let installation = try #require(RetailGameTests.installations.first { $0.profile.id == .fakk2 })
        let files = try installation.files()
        let catalog = try EntityCatalog(profile: .fakk2, addOn: nil, files: files)
        var looks = EntityLooks(profile: .fakk2, catalog: catalog, files: files)
        let entities = ["trangler/tr_vine", "vymith/vymith", "claw/claw"].map {
            Self.entity(["classname": "script_model", "model": "monster/\($0).tik"])
        }
        await looks.loadModels(of: entities)
        for entity in entities { #expect(looks.look(of: entity).model?.mesh.surfaces.isEmpty == false) }
    }

    @Test(
        "A new entity of a class from a model file has the model that the game's own maps give it", .tags(.retailData))
    func ownModels() throws {
        let installation = try #require(RetailGameTests.installations.first { $0.profile.id == .fakk2 })
        let catalog = try EntityCatalog(profile: .fakk2, addOn: nil, files: try installation.files())
        var counts = (same: 0, other: 0)
        for map in try MapCorpus.fakk2.maps() {
            guard let document = try? MapDocument(bytes: map.bytes, file: map.name, dialect: GameProfile.fakk2.map)
            else { continue }
            for entity in document.entities {
                guard let own = catalog[entity.className]?.ownModel, let model = entity.value(forKey: "model") else {
                    continue
                }
                if model.lowercased() == own.lowercased() { counts.same += 1 } else { counts.other += 1 }
            }
        }
        print("Models in the maps: \(counts)")
        #expect(counts.same > counts.other * 10)
    }

    @Test(
        "Every class whose game names a model shows it, with its pictures", .tags(.retailData),
        arguments: RetailGameTests.installations)
    func models(_ installation: RetailGameTests.Installation) async throws {
        var files = try installation.files()
        // Quake III's one file of definitions has Team Arena's classes too.
        if installation.profile.id == .quake3, installation.addOn == nil,
            let pack = RetailGameTests.installations.first(where: {
                $0.game == installation.game && $0.addOn != nil
            })
        {
            files = try pack.files()
        }
        let profile = installation.profile
        let catalog = try EntityCatalog(profile: profile, addOn: installation.addOn, files: files)
        var looks = EntityLooks(profile: profile, catalog: catalog, files: files)
        var document = MapDocument(dialect: profile.map)
        for kind in catalog.classes { _ = try document.addEntity(Self.entity(["classname": kind.name])) }
        await looks.loadModels(of: document.entities)
        let library = try TextureLibrary(profile: profile, files: files)
        var (shown, unpainted) = (0, Set<String>())
        for kind in catalog.classes {
            let names = kind.models.map(\.path) + [kind.source]
            let model = looks.look(of: Self.entity(["classname": kind.name])).model
            guard names.contains(where: { looks.isModel($0) }) else { continue }
            shown += model == nil ? 0 : 1
            for case let name? in model?.mesh.surfaces.map(\.texture) ?? [] where looks.pictures[name] == nil {
                if try library.texture(named: name) == nil { unpainted.insert(name) }
            }
        }
        #expect(looks.problems == [:])
        #expect(unpainted.subtracting(Self.missingPictures) == [])
        #expect(shown > 0)
    }
}
