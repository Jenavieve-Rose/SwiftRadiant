// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantEntities

/// The definition files that come with SwiftRadiant read, and say what they should (T1.3).
@Suite("Bundled entity definitions")
struct BundledEntitiesTests {
    /// Every file, with how many classes it describes.
    static let files = [
        ("quake", 95), ("quake-hipnotic", 80), ("quake-rogue", 57), ("quake2", 148), ("quake2-xatrix", 25),
        ("quake2-rogue", 107), ("quake3", 102),
    ]

    @Test("Each file of id's reads without a problem, and repeats no class", arguments: files)
    func reads(name: String, count: Int) throws {
        let file = try BundledEntities.file(named: name)
        #expect(file.problems == [])
        #expect(file.classes.count == count)
        #expect(EntityCatalog([file]).classes.count == count)
        #expect(file.classes.allSatisfy { $0.source == "\(name).def" })
    }

    @Test("Ours for F.A.K.K.² reads without a problem, and describes every class")
    func fakk2() throws {
        let file = try BundledEntities.file(named: "fakk2")
        #expect(file.problems == [])
        #expect(EntityCatalog([file]).classes.count == file.classes.count)
        for entity in file.classes {
            #expect(!entity.help.isEmpty, "\(entity.name)")
            #expect(entity.flags.allSatisfy { !$0.help.isEmpty }, "\(entity.name): \(entity.flags)")
            #expect(entity.keys.allSatisfy { !$0.help.isEmpty || !$0.choices.isEmpty }, "\(entity.name)")
        }
    }

    @Test("A mission pack's file has its own flags for a class both have")
    func packs() throws {
        let push = try ["quake2", "quake2-xatrix", "quake2-rogue"].map {
            EntityCatalog([try BundledEntities.file(named: $0)])["trigger_push"]?.flags.map(\.name)
        }
        #expect(
            push == [["PUSH_ONCE"], ["PUSH_ONCE", "PUSH_PLUS", "PUSH_RAMP"], ["PUSH_ONCE", "START_OFF", "SILENT"]])
    }

    @Test("id's two mistakes in the comments are corrected")
    func corrections() throws {
        let quake3 = EntityCatalog([try BundledEntities.file(named: "quake3")])
        #expect(quake3["item_ammoregen"] != nil)
        #expect(quake3["item_doubler"] != nil)
        for (name, entity) in [("quake2", "func_plat"), ("quake2-rogue", "func_plat2")] {
            let lift = try #require(EntityCatalog([try BundledEntities.file(named: name)])[entity])
            let text = ([lift.help] + lift.keys.map(\.help)).joined(separator: " ")
            #expect(!text.contains("determoveinfoned"), "\(name)")
            #expect(text.contains("implicitly determined by"), "\(name)")
        }
    }

    @Test("A file that isn't there is an error that names it")
    func missing() {
        #expect { try BundledEntities.file(named: "quake9") } throws: { error in
            (error as? MalformedDataError)?.file == "quake9.def"
        }
    }
}
