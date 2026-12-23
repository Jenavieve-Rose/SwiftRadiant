// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import Testing

@testable import RadiantEntities

/// The `model="..."` lines of a description say what to draw for an entity (T1.3).
@Suite("Entity models")
struct EntityModelTests {
    /// Reads a description with some lines under its header.
    ///
    /// - Parameter body: The lines.
    /// - Returns: The class.
    /// - Throws: A test failure when there isn't exactly one.
    private func entity(_ body: String) throws -> EntityClass {
        let read = QuakedReader.read("/*QUAKED x (0 0 0) ? ROTTEN MEGA\n\(body)\n*/".gameBytes, file: "a.def")
        #expect(read.problems == [])
        try #require(read.classes.count == 1)
        return read.classes[0]
    }

    @Test("A plain line, one with flags, one with a skin, and one with both")
    func lines() throws {
        let read = try entity(
            """
            model="progs/a.mdl"
              model = "maps/b.bsp" flags="2"
            model="progs/c.mdl" skin="1"
            model="progs/d.mdl" flags="9" skin="2"
            """)
        #expect(
            read.models == [
                EntityModel(path: "progs/a.mdl"), EntityModel(path: "maps/b.bsp", requiredFlags: 2),
                EntityModel(path: "progs/c.mdl", skin: 1),
                EntityModel(path: "progs/d.mdl", requiredFlags: 9, skin: 2),
            ])
        #expect(read.help == "" && read.keys == [] && read.flags.allSatisfy { $0.help.isEmpty })
        #expect(read.model == "progs/a.mdl")
    }

    @Test("A word the line isn't known to have is passed over")
    func otherWords() throws {
        #expect(try entity(#"model="a.md3" frame="3" skin="1""#).models == [EntityModel(path: "a.md3", skin: 1)])
    }

    @Test(
        "A damaged line names no model, and stays in the text",
        arguments: [
            #"model="progs/a.mdl"#, #"model="""#, #"model="a.mdl" flags="x""#, #"model="a.mdl" flags="-1""#,
            #"model="a.mdl" skin="""#, #"model="a.mdl" and more"#, #"model="a.mdl"flags="2""#,
        ])
    func damaged(line: String) throws {
        let read = try entity(line)
        #expect(read.models == [] && read.keys == [])
        #expect(read.help == line)
    }

    @Test("A key called model is still a key")
    func key() throws {
        let read = try entity("\"model\" the model to show\nmodel = a model")
        #expect(read.models == [] && read.keys.map(\.name) == ["model"])
    }

    @Test("The line whose flags are all set, the one with most flags first")
    func choice() throws {
        let read = try entity(
            """
            model="plain"
            model="one" flags="1"
            model="two" flags="2"
            model="both" flags="3"
            """)
        let chosen = [0, 1, 2, 3, 4, 7].map { read.model(spawnFlags: $0)?.path }
        #expect(chosen == ["plain", "one", "two", "both", "plain", "both"])
    }

    @Test("Of lines with as many flags, the first; with no line that fits, none")
    func ties() throws {
        let read = try entity("model=\"first\" flags=\"1\"\nmodel=\"second\" flags=\"2\"")
        #expect(read.model(spawnFlags: 3)?.path == "first")
        #expect(read.model(spawnFlags: 0) == nil && read.model == nil)
    }

    @Test("The lines change nothing else in a description of ours", arguments: BundledEntitiesTests.files)
    func descriptions(name: String, count: Int) throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Sources/RadiantEntities/Resources")
        let text = try String(contentsOf: folder.appending(path: "\(name).def"), encoding: .utf8)
        let without = text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasPrefix("model=") }.joined(separator: "\n")
        #expect(without != text)
        let read = QuakedReader.read(text.gameBytes, file: name).classes
        let bare = QuakedReader.read(without.gameBytes, file: name).classes
        #expect(read.count == count && bare.count == count)
        for (entity, plain) in zip(read, bare) {
            #expect(entity.help == plain.help && entity.keys == plain.keys, "\(entity.name)")
            #expect(entity.flags == plain.flags && !entity.help.contains("model=\""), "\(entity.name)")
        }
    }

    @Test("The models of id's games are those their code sets")
    func bundled() throws {
        let catalog = { (name: String) in EntityCatalog([try BundledEntities.file(named: name)]) }
        let quake = try catalog("quake")
        let health = [0, 1, 2].map { quake["item_health"]?.model(spawnFlags: $0)?.path }
        #expect(health == ["maps/b_bh25.bsp", "maps/b_bh10.bsp", "maps/b_bh100.bsp"])
        #expect(quake["item_shells"]?.model(spawnFlags: 1)?.path == "maps/b_shell1.bsp")
        #expect(quake["item_armor2"]?.models == [EntityModel(path: "progs/armor.mdl", skin: 1)])
        #expect(quake["item_weapon"]?.model(spawnFlags: 1 | 2 | 8)?.path == "maps/b_rock1.bsp")
        #expect(quake["info_player_start"]?.models == [] && quake["trigger_once"]?.models == [])
        #expect(try catalog("quake-rogue")["monster_knight"]?.model(spawnFlags: 2)?.skin == 1)
        let quake2 = try catalog("quake2")
        #expect(quake2["monster_soldier"]?.model(spawnFlags: 0)?.skin == 2)
        #expect(quake2["monster_tank"]?.model(spawnFlags: 0)?.skin == 0)
        #expect(quake2["monster_tank_commander"]?.model(spawnFlags: 0)?.skin == 2)
        #expect(quake2["item_health"]?.model == "models/items/healing/medium/tris.md2")
        #expect(quake2["weapon_shotgun"]?.model == "models/weapons/g_shotg/tris.md2")
        let quake3 = try catalog("quake3")
        #expect(quake3["weapon_rocketlauncher"]?.model == "models/weapons2/rocketl/rocketl.md3")
    }
}
