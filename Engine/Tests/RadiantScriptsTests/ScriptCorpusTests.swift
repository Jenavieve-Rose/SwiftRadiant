// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFileSystem
import RadiantTestSupport
import Testing

@testable import RadiantScripts

/// All of F.A.K.K.²'s own scripts (T5.3).
@Suite("The game's scripts", .enabled(if: InstalledGame.fakk2.directory != nil))
struct ScriptCorpusTests {
    @Test("Every report about the game's own scripts is a slip that was looked at")
    func reports() throws {
        let root = try #require(InstalledGame.fakk2.directory)
        let files = try GameFiles(folders: GameFolders(roots: [root], games: ["fakk"]))
        let commands = try ScriptCommands.bundled(named: "fakk2")
        // Those in the other folders are lists of items, effects and actors' states, which no thread reads.
        let paths = files.records(under: "maps/", endingIn: [".scr"]).map(\.path).sorted()
        #expect(paths.count == 127)
        var found: Set<ScriptProblem> = []
        for path in paths {
            var checker = ScriptChecker(level: path, commands: commands) { try? files.contents(of: $0) }
            found.formUnion(checker.problems)
        }
        // Conditions with nothing after them, in `maf207` to `maf211` and in `training`. They do nothing.
        let empty = found.filter { $0.message.hasPrefix("A command is missing after ") }
        #expect(empty.count == 46)
        let rest = found.subtracting(empty).sorted { ($0.file, $0.line) < ($1.file, $1.line) }
        #expect(rest.map { "\($0.file):\($0.line) \($0.message)" } == Self.slips)
    }

    /// The other slips: each was looked at in the script.
    private static let slips = [
        "maps/cal902_cinemas.scr:303 “.2” isn’t a command",
        "maps/fakkhouse.scr:24 “ALL” isn’t a command",
        "maps/fakkhouse.scr:53 There is no label “Trainer_Forgot_Guns” in maps/fakkhouse_cinemas.scr",
        "maps/fakkhouse_demo.scr:24 “ALL” isn’t a command",
        "maps/fakkhouse_demo.scr:53 There is no label “Trainer_Forgot_Guns” in maps/fakkhouse_demo_cinemas.scr",
        "maps/fog.scr:338 There is no label “VMAMA_AMBUSH3_THREAD”",
        "maps/fog.scr:1116 “\\=====” isn’t a command",
        "maps/fog.scr:1215 “\\=====” isn’t a command",
        "maps/maf207.scr:196 Nothing says what “$flames1_out_camera” is to do",
        "maps/maf208.scr:257 Nothing says what “$end_hole_camera1” is to do",
        "maps/maf208.scr:265 “$dick” isn’t a command",
        "maps/maf211.scr:258 Nothing says what “$rope_door1_camera” is to do",
        "maps/maf211.scr:314 Nothing says what “$axe_statues_camera” is to do",
        "maps/maf211.scr:353 Nothing says what “$stone1_placement_door_camera” is to do",
        "maps/shield.scr:2628 “/-----------------------” isn’t a command",
        "maps/shield.scr:4583 “/------------” isn’t a command",
        "maps/swamp3_cinemas.scr:65 There is no label “horde_group1_thread”",
        "maps/towncenter_evil.scr:563 “horde_loop1_loop” isn’t a command",
        "maps/under.scr:918 “\\=======” isn’t a command",
        "maps/under_demo.scr:930 “\\=======” isn’t a command",
    ]
}
