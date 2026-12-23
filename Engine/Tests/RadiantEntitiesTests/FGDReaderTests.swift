// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantEntities

/// `.fgd` files become the same entity classes as `QUAKED` comments do.
@Suite("FGD files")
struct FGDReaderTests {
    /// A file with a base class, both shapes, flags, choices and comments.
    private let example = """
        // A game definition file
        @mapversion(220)
        @baseclass = Appearflags [
        	spawnflags(Flags) = [
        		256 : "Not on Easy" : 0
        		2048 : "Not in Deathmatch" : 1
        	]
        ]
        @baseclass base(Appearflags) size(-16 -16 0, 16 16 56) color(0 200 0) = Monster
        [
        	targetname(target_source) : "Name"
        ]
        @PointClass base(Monster) model({ "path": "progs/ogre.mdl" }) = monster_ogre : "Ogre, " + "with a chainsaw"
        [
        	spawnflags(flags) = [ 1 : "Ambush" : 0 : "Waits until it sees you" ]
        	health(integer) : "Health" : 200 : "How much it takes"
        ]
        @SolidClass color(0 128 255) = func_door : "Door"
        [
        	sounds(choices) : "Sound" : 2 : "What it plays" =
        	[
        		0 : "Silent"
        		2 : "Base"
        	]
        	target(target_destination) : "Target"
        	message(string) : "Message" : "Locked"
        ]
        """

    @Test("Classes take what their bases have, and the example reads without a problem")
    func inherits() throws {
        let read = FGDReader.read(example.gameBytes, file: "quake.fgd")
        #expect(read.problems == [])
        #expect(read.classes.map(\.name) == ["monster_ogre", "func_door"])
        let ogre = read.classes[0]
        #expect(ogre.shape == .point(Bounds(minimum: Vector3(-16, -16, 0), maximum: Vector3(16, 16, 56))))
        #expect(ogre.help == "Ogre, with a chainsaw" && ogre.model == "progs/ogre.mdl")
        #expect(ogre.flags.map(\.bit) == [0, 8, 11] && ogre.flags.map(\.name)[0] == "Ambush")
        #expect(ogre.flags[0].help == "Waits until it sees you" && ogre.flags[2].isOnByDefault)
        #expect(ogre.keys.map(\.name) == ["targetname", "health"])
        #expect(ogre.keys[1].standard == "200" && ogre.keys[1].kind == .integer)
        let green = try #require(ogre.color)
        #expect(abs(green.y - 200 / 255) < 0.001)
    }

    @Test("Choices, targets and text keep their kinds")
    func kinds() {
        let door = FGDReader.read(example.gameBytes, file: "quake.fgd").classes[1]
        #expect(door.shape == .brush && door.keys.map(\.kind) == [.choices, .target, .text])
        #expect(door.keys[0].choices == [.init(value: "0", title: "Silent"), .init(value: "2", title: "Base")])
        #expect(door.keys[0].standard == "2" && door.keys[0].title == "Sound" && door.keys[0].help == "What it plays")
        #expect(door.keys[2].standard == "Locked")
    }

    @Test("A base class can stand after the classes that use it, and one that is its own base ends")
    func laterBase() {
        let text = """
            @PointClass base(Fog) = a [ b(string) : "B" ]
            @baseclass size(-1 -1 -1, 1 1 1) color(255 0 0) = Fog [ fog(string) : "Fog" ]
            @baseclass base(Loop) = Loop [ c(string) : "C" ]
            @PointClass base(Loop) = d []
            """
        let read = FGDReader.read(text.gameBytes, file: "a.fgd")
        #expect(read.problems == [] && read.classes.map(\.name) == ["a", "d"])
        #expect(read.classes[0].keys.map(\.name) == ["fog", "b"] && read.classes[0].color == SIMD3(1, 0, 0))
        #expect(read.classes[0].shape == .point(Bounds(minimum: Vector3(-1, -1, -1), maximum: Vector3(1, 1, 1))))
        #expect(read.classes[1].keys.map(\.name) == ["c"])
    }

    @Test("A mistake is reported by line, and the classes after it still read")
    func mistakes() {
        let text =
            "@PointClass = a [\n\tx(integer : \"X\"\n]\n@PointClass = b []\n@PointClass base(nobody) = c []\n@PointClass = d ["
        let read = FGDReader.read(text.gameBytes, file: "b.fgd")
        #expect(read.classes.map(\.name) == ["b", "c"])
        #expect(read.problems.map(\.line) == [2, 5, 6])
    }
}

/// Descriptions from several places make one catalogue.
@Suite("Entity catalogue")
struct EntityCatalogTests {
    /// Reads classes from text.
    ///
    /// - Parameters:
    ///   - text: `QUAKED` comments.
    ///   - file: The file's name.
    /// - Returns: What was read.
    private func read(_ text: String, _ file: String) -> EntityFile { QuakedReader.read(text.gameBytes, file: file) }

    @Test("The first description of a name wins, and names match in any case")
    func firstWins() {
        let catalog = EntityCatalog([
            read("/*QUAKED light (0 1 0) (-8 -8 -8) (8 8 8)\nours\n*/", "ours.def"),
            read("/*QUAKED Light (1 0 0) ?\ntheirs\n*/\n/*QUAKED Door (1 0 0) ?\n*/\n/*QUAKED bad\n*/", "theirs.tik"),
        ])
        #expect(catalog.classes.map(\.name) == ["Door", "light"])
        #expect(catalog["LIGHT"]?.help == "ours" && catalog["door"] != nil && catalog["window"] == nil)
        #expect(catalog.problems.count == 1)
    }
}
