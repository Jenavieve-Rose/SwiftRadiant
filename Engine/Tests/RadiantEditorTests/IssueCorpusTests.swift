// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEntities
import RadiantFileSystem
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantScripts
import RadiantTestSupport
import Testing

@testable import RadiantEditor

/// The issues of real maps, and that a fix clears them (T5.2).
@MainActor
@Suite("Issues of real maps", .tags(.retailData))
struct IssueCorpusTests {
    @Test(
        "Fixing all issues of a map leaves none that can be fixed, and makes no other",
        arguments: MapCorpus.found.filter { GameID(rawValue: $0.rawValue) != nil })
    func fixes(corpus: MapCorpus) async throws {
        let id = try #require(GameID(rawValue: corpus.rawValue))
        let profile = GameProfile.profile(for: id)
        let folder = try #require(InstalledGame(rawValue: id.rawValue)?.directory)
        let files = try GameFiles(
            folders: GameFolders(
                roots: [folder], games: [profile.files.baseFolder], archives: profile.files.archives))
        let library = try TextureLibrary(profile: profile, files: files)
        let catalog = try EntityCatalog(profile: profile, addOn: nil, files: files)
        let commands = profile.features.contains(.scripts) ? try ScriptCommands.bundled(named: id.rawValue) : nil
        var totals: [MapIssue.Kind: Int] = [:]
        var tooSmall = 0
        for map in try corpus.maps() {
            let document = try MapDocument(bytes: map.bytes, file: map.name, dialect: profile.map)
            var looks = EntityLooks(profile: profile, catalog: catalog, files: files)
            await looks.loadModels(of: Array(document.entities))
            let names = Set(document.entities.lazy.flatMap(\.brushes).flatMap(\.faces).map { $0.texture.lowercased() })
            let missing = names.filter { !library.hasTexture(named: $0) }
            let shaders = Dictionary(uniqueKeysWithValues: names.map { ($0, library.shaderProblems(of: $0)) })
            let level = "maps/\(map.name.split(separator: "/").last?.dropLast(4) ?? "").scr"
            let scripts = commands.map { ScriptFacts(level: level, commands: $0) { try? files.contents(of: $0) } }
            let facts = IssueFacts(
                catalog: catalog, missingTextures: missing, shaderProblems: shaders, scripts: scripts
            ) { [looks] in looks.missingModel(of: $0) }
            var checker = IssueChecker()
            let found = await checker.check(document, facts: facts)
            for issue in found { totals[issue.kind, default: 0] += 1 }

            let session = EditorSession(profile: profile)
            try session.edit("Open") { map throws(MapEditError) in map = document }
            let tools = EditorTools(session: session)
            tools.fix(found)
            let locked = document.untouchableObjects
            let left = await checker.check(session.document, facts: facts)
            let isTooSmall = { (issue: MapIssue) in
                guard issue.kind == .movedWall else { return false }
                tooSmall += 1
                let brush = document.entities.lazy.flatMap(\.brushes).first { $0.id == issue.objects[0] }
                return brush?.asCompiled(by: profile.map) == nil
            }
            let known = Set(found.map(\.id))
            let odd = left.filter { issue in
                !known.contains(issue.id)
                    || (issue.hasFix && !isTooSmall(issue) && locked.isDisjoint(with: issue.objects))
            }
            #expect(odd.isEmpty, "\(map.name): \(odd.prefix(3).map { "\($0.kind): \($0.text)" }), \(odd.count) in all")
        }
        let counts = totals.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        print("\(corpus): \(counts), too small \(tooSmall)")
    }
}
