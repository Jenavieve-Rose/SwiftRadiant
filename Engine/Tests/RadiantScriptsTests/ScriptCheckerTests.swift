// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantScripts

/// Looking for mistakes in the scripts of a map (T5.3).
@Suite("Checking scripts")
struct ScriptCheckerTests {
    /// Returns a checker of a map with some scripts.
    ///
    /// - Parameter files: The scripts by path. The map's is `maps/test.scr`.
    /// - Returns: The checker.
    /// - Throws: `MalformedDataError` when the list of commands can't be read.
    private func checker(_ files: [String: String]) throws -> ScriptChecker {
        ScriptChecker(level: "maps/test.scr", commands: try .bundled(named: "fakk2")) { path in
            files[path].map { Array($0.utf8) }
        }
    }

    /// Returns what is wrong in a script.
    ///
    /// - Parameter text: The script of the map.
    /// - Returns: `line: message` for each problem.
    /// - Throws: `MalformedDataError` when the list of commands can't be read.
    private func problems(_ text: String) throws -> [String] {
        var checker = try checker(["maps/test.scr": text])
        return checker.problems.map { "\($0.line): \($0.message)" }
    }

    @Test("Everything Ritual's scripts do is right")
    func right() throws {
        let text = """
            start:
            thread later
            $player model julie_leather.tik
            local.origin vector $door
            local.origin vector_add "0 0 -64"
            $door origin local.origin
            level.count = 1
            level.count += 2
            level.count ifequal 3 thread later
            level.count ifless 3 $door notsolid
            $door ontrigger later
            $guard ifnear $player 64 goto later
            $guard ifskill 2 health 100
            $guard killthread later
            killthread lat*
            local.guard moveto $spot
            *12 remove
            skipthread null
            Skipthread ""
            thread dialog::hello
            waitForPlayer
            WAIT 2
            end
            later:
            end
            """
        let found = try problems(text)
        #expect(found == [])
    }

    @Test("Commands that nobody knows, or that miss a part, are named with their line")
    func commands() throws {
        let text = """
            start:
            $door moveupp 64
            jumpe
            moveto $door
            $door
            level.count ifequal 3
            level.count ifequal 3 jumpp
            level.count IfEqual 3 end
            $guard ifskill 2 helth 100
            thread
            $a 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20
            end
            """
        let found = try problems(text)
        #expect(
            found == [
                "2: “moveupp” isn’t a command",
                "3: “jumpe” isn’t a command",
                "4: “moveto” needs an entity before it, such as $name",
                "5: Nothing says what “$door” is to do",
                "6: A command is missing after “ifequal”",
                "7: “jumpp” isn’t a command",
                "8: “IfEqual” must be written “ifequal” after a variable",
                "9: “helth” isn’t a command",
                "10: “thread” needs a label",
                "11: The line has more than 20 words, and the game leaves the rest out",
                "11: “1” isn’t a command",
            ])
    }

    @Test("Labels are looked for where the game does, and in the other scripts")
    func labels() throws {
        var checker = try checker([
            "maps/test.scr": """
            start:
            thread nowhere
            thread Later
            thread other.scr::there
            thread other.scr::nowhere
            goto global/gone.scr::there
            $door onuse nowhere2
            thread local.label
            end
            later:
            end
            """,
            "maps/other.scr": "there:\n$door ontrigger later\nthread later\nthread fromhere\nfromhere:\nbad\nend",
            "maps/unused.scr": "bad",
        ])
        #expect(
            checker.problems.map { "\($0.file) \($0.line): \($0.message)" } == [
                "maps/test.scr 2: There is no label “nowhere”",
                "maps/test.scr 3: There is no label “Later”, but there is “later”",
                "maps/test.scr 5: There is no label “nowhere” in maps/other.scr",
                "maps/test.scr 6: The game has no script “global/gone.scr”",
                "maps/test.scr 7: There is no label “nowhere2”",
                "maps/other.scr 3: There is no label “later”",
                "maps/other.scr 6: “bad” isn’t a command",
            ])
        #expect(checker.problem(withLabel: "later") == nil && checker.problem(withLabel: "other.scr::there") == nil)
        #expect(checker.problem(withLabel: "nowhere") == "There is no label “nowhere”")
        #expect(checker.problem(withLabel: "gone.scr::a") == "The game has no script “maps/gone.scr”")
    }

    @Test("A script that the game would read past its end is named", arguments: ["start:\nwait 1", "end\n\nstart:"])
    func unfinished(text: String) throws {
        let found = try problems(text)
        #expect(
            found.count == 1 && found[0].hasSuffix("The script needs “end” after this line, or the game stops here"))
        let whole = try problems(text + "\nEND\n\u{1A}")
        #expect(whole == [])
    }

    @Test("A map without a script, and an empty one, are no trouble")
    func nothing() throws {
        var checker = try checker([:])
        #expect(checker.problems.isEmpty && !checker.hasLevelScript)
        #expect(checker.problem(withLabel: "start") == "The game has no script “maps/test.scr”")
        #expect(try problems("") == [])
    }

    @Test("The commands of an entity's key are checked too")
    func keys() throws {
        let checker = try checker([:])
        #expect(checker.problems(inKey: #"rendereffects +skyorigin\n"#) == [])
        #expect(checker.problems(inKey: #"\n"#) == [] && checker.problems(inKey: "") == [])
        #expect(checker.problems(inKey: #"notsolid\nhidde\norigin "0 0 1""#) == ["“hidde” isn’t a command"])
        #expect(checker.problems(inKey: #"start:\nhide"#) == ["The label “start” does nothing in a key"])
    }
}
