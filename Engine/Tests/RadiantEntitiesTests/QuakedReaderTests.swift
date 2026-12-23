// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantEntities

/// `QUAKED` comments become entity classes, as id's, Ritual's and mods' files write them.
@Suite("QUAKED comments")
struct QuakedReaderTests {
    /// Reads text that holds one description.
    ///
    /// - Parameter text: The text.
    /// - Returns: The class.
    /// - Throws: A test failure when there isn't exactly one.
    private func one(_ text: String) throws -> EntityClass {
        let read = QuakedReader.read(text.gameBytes, file: "a.c")
        #expect(read.problems == [])
        try #require(read.classes.count == 1)
        return read.classes[0]
    }

    @Test("A brush entity has flags by their bits, and keys with what they do")
    func door() throws {
        let door = try one(
            """
            /*QUAKED func_door (0 .5 .8) ? START_OPEN x CRUSHER
            TOGGLE		wait in both states.
            START_OPEN	the door moves to its destination when spawned.

            "angle"		determines the opening direction
            "speed"		movement speed (100 default)
            "lip"	lip remaining at end of move (8 default)
            Set "sounds" to one of the following:
            1) stone
            2)	base
            */
            """)
        #expect(door.name == "func_door" && door.shape == .brush && door.color == SIMD3(0, 0.5, 0.8))
        #expect(door.flags.map(\.name) == ["START_OPEN", "CRUSHER"])
        #expect(door.flags.map(\.bit) == [0, 2])
        #expect(door.flags[0].help == "the door moves to its destination when spawned.")
        #expect(door.keys.map(\.name) == ["angle", "speed", "lip", "sounds"])
        #expect(door.keys[1].help == "movement speed (100 default)" && door.keys[1].standard == "100")
        #expect(door.keys[3].choices == [.init(value: "1", title: "stone"), .init(value: "2", title: "base")])
        #expect(door.source == "a.c" && door.line == 1)
        #expect(door.help.hasPrefix("TOGGLE"))
    }

    @Test("A point entity has its box; the text may run on from the first line")
    func point() throws {
        let light = try one(
            "int a;\n/*QUAKED light (0 1 0) (-8 -8 -8) (8 8 8) START_OFF\nNon-displayed light.\nDefault light value is 300\n*/"
        )
        #expect(light.shape == .point(Bounds(minimum: Vector3(-8, -8, -8), maximum: Vector3(8, 8, 8))))
        #expect(light.line == 2 && light.help.contains("Non-displayed light."))
    }

    @Test("The header is read however it is spaced, and wherever the comment puts it")
    func spacing() throws {
        #expect(
            try one("/*QUAKED Enemies_FleshBinder_G(1 0.5 0) (-32 -32 0) (32 32 128)\nBad guy\n*/").name
                == "Enemies_FleshBinder_G")
        #expect(
            try one("/*\nQUAKED weapon_boomer (.3 .3 1) (-16 -16 -16) (16 16 16) TRIGGER_SPAWN\n*/").flags.map(\.name)
                == ["TRIGGER_SPAWN"])
        #expect(
            try one("/*\n * QUAKED func_wall (0 .5 .8) ?\n * This is just a solid wall\n */").help
                == "This is just a solid wall")
        #expect(
            try one(
                "/*****************************************************************************\n/*QUAKED x (0 0 0) ?\n*/"
            ).name == "x")
        #expect(
            try one("/*QUAKED Objects_Button (0.75 0 0) (0 0 0) (0 0 0) MULTI-STATE\r\nButton\r\n*/").flags[0].name
                == "MULTI-STATE")
    }

    @Test("A dash between a name and its text belongs to neither")
    func dashes() throws {
        let plat = try one(
            "/*QUAKED plat (0 0 0) ? LOW\nLOW - a short trigger\n\"lip\" - what is left, -1 for none\n*/")
        #expect(plat.flags[0].help == "a short trigger" && plat.keys[0].help == "what is left, -1 for none")
    }

    @Test("The style of mods' .def files: sections, a colon after the key, and a model")
    func sections() throws {
        let goal = try one(
            """
            /*QUAKED item_goal (1 0 0) (-8 -8 -8) (8 8 8) ? SUSPENDED
            -------- KEYS --------
            "target" : what it fires
            "angles" : pitch, yaw and roll
            -------- SPAWNFLAGS --------
            SUSPENDED : it hangs in the air.
            -------- MODEL FOR RADIANT ONLY - DO NOT SET THIS AS A KEY --------
            model="models/flags/r_flag.md3"
            */
            """)
        #expect(goal.keys.map(\.name) == ["target", "angles"] && goal.keys[0].help == "what it fires")
        #expect(goal.flags.last?.name == "SUSPENDED" && goal.flags.last?.help == "it hangs in the air.")
        #expect(goal.model == "models/flags/r_flag.md3")
    }

    @Test("Other comments are not descriptions; a broken one is reported by line, and what can be read is")
    func broken() {
        let text =
            "/*\n== QUAKED FUNCTIONS */\n// QUAKED\n/*QUAKED bad (1 0) ?\n*/\n/*QUAKED good (1 0 0) ?\n*/\n/*QUAKED open (1 0 0) ?"
        let read = QuakedReader.read(text.gameBytes, file: "b.def")
        #expect(read.classes.map(\.name) == ["good", "open"])
        #expect(read.problems.map(\.line) == [4, 8])
        #expect(read.problems.allSatisfy { $0.file == "b.def" })
    }
}
