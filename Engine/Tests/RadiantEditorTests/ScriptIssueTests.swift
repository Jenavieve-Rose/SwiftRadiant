// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGames
import RadiantMap
import RadiantScripts
import Testing

@testable import RadiantEditor

/// Issues of a map's scripts and shaders (T5.3).
@MainActor
@Suite("Issues of scripts and shaders")
struct ScriptIssueTests {
    /// The game's scripts, by path.
    private static let files = [
        "maps/test.scr": "start:\nwait 1\njumpe\nend\nopen:\nend",
        "maps/hub.scr": "horde:\n$a\nend",
        "maps/fine.scr": "start:\nend",
    ]

    /// Returns what the checker has to know.
    ///
    /// - Parameters:
    ///   - level: The path of the map's script, or `nil` for a map that was never saved.
    ///   - revision: The number of the scripts' version.
    ///   - files: The scripts.
    /// - Returns: The facts.
    /// - Throws: An error when the list of commands is missing.
    private func facts(
        level: String? = "maps/test.scr", revision: Int = 0, files: [String: String] = Self.files
    ) throws -> IssueFacts {
        let scripts = ScriptFacts(level: level, commands: try .bundled(named: "fakk2"), revision: revision) { path in
            files[path].map { Array($0.utf8) }
        }
        return IssueFacts(scripts: scripts)
    }

    /// Returns an entity with a key.
    ///
    /// - Parameters:
    ///   - key: The key.
    ///   - value: Its value.
    /// - Returns: The entity, as a map has it.
    private func entity(_ key: String, _ value: String) -> String {
        "{\n\"classname\" \"info_notnull\"\n\"\(key)\" \"\(value)\"\n}"
    }

    @Test("Labels that entities name are looked for, and the scripts that they run are checked")
    func labels() async throws {
        let tools = try IssueTests.open(
            .fakk2,
            entities: [
                entity("thread", "open"), entity("Thread", "gone"), entity("pickup_thread", "gone"),
                entity("thread", "hub.scr::horde"), entity("target", "gone"), entity("thread", ""),
            ])
        let entities = tools.session.document.entities.map(\.id)
        var checker = IssueChecker()
        let found = await checker.check(tools.session.document, facts: try facts())
            .filter { $0.kind != .missingTarget }
        #expect(found.map(\.kind) == [.missingLabel, .scriptProblem, .scriptProblem])
        #expect(
            found.map(\.text) == [
                "There is no label “gone”", "test.scr, line 3: “jumpe” isn’t a command",
                "hub.scr, line 2: Nothing says what “$a” is to do",
            ])
        #expect(found.map(\.objects) == [[entities[2], entities[3]], [], []] && found.allSatisfy { !$0.hasFix })
        #expect(Set(found.map(\.id)).count == 3)
        // The scripts are read again only when they may have changed.
        #expect(await checker.check(tools.session.document, facts: try facts(files: [:])).count == found.count + 1)
        let again = await checker.check(tools.session.document, facts: try facts(revision: 1, files: [:]))
        #expect(
            again.filter { $0.kind == .missingLabel }.map(\.text) == [
                "The game has no script “maps/test.scr”", "The game has no script “maps/hub.scr”",
            ])
    }

    @Test("The world can name its script, and a new map has none")
    func level() async throws {
        let tools = try IssueTests.open(.fakk2, entities: [entity("thread", "gone")])
        var checker = IssueChecker()
        #expect(await checker.check(tools.session.document, facts: try facts(level: nil)).isEmpty)
        let world = try #require(tools.session.document.world).id
        try tools.setKey("script", to: "fine.scr", of: [world])
        let found = await checker.check(tools.session.document, facts: try facts(level: nil))
        #expect(found.map(\.kind) == [.missingLabel])
    }

    @Test("The mistakes in a script go when nothing names it any more, and come back with its name")
    func scriptNoLongerNamed() async throws {
        let tools = try IssueTests.open(.fakk2, entities: [entity("thread", "hub.scr::horde")])
        let holder = tools.session.document.entities[1].id
        var checker = IssueChecker()
        var texts: [[String]] = []
        for label in ["hub.scr::horde", "open", "hub.scr::horde"] {
            try tools.setKey("thread", to: label, of: [holder])
            texts.append(await checker.check(tools.session.document, facts: try facts()).map(\.text))
        }
        let own = "test.scr, line 3: “jumpe” isn’t a command"
        let hub = "hub.scr, line 2: Nothing says what “$a” is to do"
        #expect(texts == [[own, hub], [own], [own, hub]])
    }

    @Test("The commands in a key are checked")
    func keys() async throws {
        let tools = try IssueTests.open(
            .fakk2, entities: [entity("script", "notsolid\\nhidde\\n"), entity("script", "hide\\n")])
        var checker = IssueChecker()
        let found = await checker.check(tools.session.document, facts: try facts(level: nil))
        #expect(found.map(\.text) == ["info_notnull: “hidde” isn’t a command"])
        #expect(found.map(\.objects) == [[tools.session.document.entities[1].id]])
    }

    @Test("A shader's problems are named once, with every brush that shows it")
    func shaders() async throws {
        let tools = try IssueTests.open(
            .quake3,
            [
                IssueTests.brush(texture: "Base/Wall"),
                IssueTests.brush([64, 0, 0], [128, 64, 64], texture: "base/wall"),
            ])
        var checker = IssueChecker()
        let facts = IssueFacts(shaderProblems: ["base/wall": ["a.shader, line 3: bad"], "base/other": ["no"]])
        let found = await checker.check(tools.session.document, facts: facts)
        #expect(found.map(\.kind) == [.shaderProblem] && found.map(\.text) == ["a.shader, line 3: bad"])
        #expect(found.first?.objects.count == 2)
    }
}
