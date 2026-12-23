// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import RadiantEditor
import RadiantEntities
import RadiantFileSystem
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantInterface

/// The pictures of the texture browser and the fields of the Face tab (4.2, T4.7).
@Suite("The texture browser")
struct TextureBrowserTests {
    @Test("Every texture of a game shows, or says why not", .tags(.retailData), arguments: InstalledGame.installed)
    func pictures(game: InstalledGame) async throws {
        let profile = GameProfile.profile(for: GameID(rawValue: game.rawValue) ?? .quake)
        let root = try #require(game.directory)
        let files = try GameFiles(
            folders: GameFolders(roots: [root], games: [profile.files.baseFolder], archives: profile.files.archives))
        let assets = await GameAssets(profile: profile, files: files)
        let names = try #require(assets.library?.names)
        let catalog = BrowserCatalog(textures: names)
        #expect(!names.isEmpty && catalog.names(in: .all) == names)
        var reasons: [String: Int] = [:]
        var pictures = 0
        await withTaskGroup { group in
            for range in ParallelStage.ranges(count: names.count, size: 64) {
                group.addTask {
                    var found: [TextureThumbnail] = []
                    for name in names[range] { found.append(await assets.thumbnail(of: name)) }
                    return found
                }
            }
            for await found in group {
                for thumbnail in found {
                    switch thumbnail {
                    case .picture(let image, let width, let height):
                        pictures += 1
                        #expect(max(image.width, image.height) == min(max(width, height), TextureThumbnail.size))
                    case .problem(let reason): reasons[reason, default: 0] += 1
                    }
                }
            }
        }
        print("\(game.rawValue): \(pictures) of \(names.count) show, \(catalog.groups.count) folders, \(reasons)")
        #expect(pictures + reasons.values.reduce(0, +) == names.count)
        #expect(pictures > names.count * 3 / 4 && !reasons.keys.contains { $0.contains("no such") })
    }

    @Test(
        "Every entity and model of a game has a picture, a symbol or a box", .tags(.retailData),
        arguments: InstalledGame.installed)
    func items(game: InstalledGame) async throws {
        let profile = GameProfile.profile(for: GameID(rawValue: game.rawValue) ?? .quake)
        let root = try #require(game.directory)
        let files = try GameFiles(
            folders: GameFolders(roots: [root], games: [profile.files.baseFolder], archives: profile.files.archives))
        let assets = await GameAssets(profile: profile, files: files)
        let catalog = try EntityCatalog(profile: profile, addOn: nil, files: files)
        let looks = EntityLooks(profile: profile, catalog: catalog, files: files)
        let models = await looks.modelNames()
        #expect(models.isEmpty == (catalog.modelClass == nil))
        let jobs =
            catalog.classes.map { ($0, String?.none) }
            + (catalog.modelClass.map { kind in models.map { (kind, $0) } } ?? [])
        var counts: [String: Int] = [:]
        var boxes: [String] = []
        await withTaskGroup { group in
            for range in ParallelStage.ranges(count: jobs.count, size: 16) {
                group.addTask {
                    var found: [(String, String)] = []
                    for (kind, model) in jobs[range] {
                        let thumbnail = await MapScene.thumbnail(of: kind, model: model, looks: looks, assets: assets)
                        let name = String("\(thumbnail)".prefix { $0 != "(" })
                        found.append((model == nil ? name : "model \(name)", model ?? kind.name))
                    }
                    return found
                }
            }
            for await found in group {
                for (name, item) in found {
                    counts[name, default: 0] += 1
                    if name == "model box" { boxes.append(item) }
                }
            }
        }
        #expect(counts["picture", default: 0] > 0 && counts["brushes", default: 0] > 0)
        // What has no picture has nothing to draw: effects and hand markers, and files whose mesh the game lacks.
        var reasons: [String: Int] = [:]
        for model in boxes {
            var alone = looks
            let entity = MapDocument.Entity(pairs: try #require(catalog.modelClass).firstPairs(model: model))
            await alone.loadModels(of: [entity])
            let mesh = alone.look(of: entity).model?.mesh
            let reason = alone.problems.values.first ?? (mesh?.surfaces.isEmpty == true ? "no triangles" : nil)
            reasons[try #require(reason, "\(model) should have a picture"), default: 0] += 1
        }
        print("\(game.rawValue): \(counts); models without a picture: \(reasons)")
    }

    @Test("A field reads numbers and nothing else, and writes them short")
    @MainActor
    func numbers() {
        #expect(NumberField.number(" -1.25 ") == -1.25 && NumberField.number("0") == 0)
        #expect(["", "x", "nan", "inf", "1e300"].allSatisfy { NumberField.number($0) == nil })
        #expect(NumberField.text(nil) == "" && NumberField.text(-0.0) == "0")
        #expect(NumberField.text(0.33333333) == "0.3333")
    }
}
