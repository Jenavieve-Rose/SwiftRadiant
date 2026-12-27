// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantTestSupport
import Testing

@testable import RadiantCompile

@Suite("What a game is played with")
struct GameProgramTests {
    /// The folder of a bottle's drive.
    private static let drive = "/Users/me/Library/Application Support/CrossOver/Bottles/Old Games/drive_c"

    @Test("An app and a program in a bottle can be chosen, and nothing else")
    func choosing() throws {
        let app = try #require(GameProgram(at: URL(filePath: "/Applications/My Game.app/")))
        #expect(app == .app(path: "/Applications/My Game.app"))
        #expect(app.name == "My Game" && app.gameFolder == nil && !app.exists)
        let program = try #require(GameProgram(at: URL(filePath: Self.drive + "/The Game/game.EXE")))
        #expect(program == .bottled(path: Self.drive + "/The Game/game.EXE", bottle: "Old Games"))
        #expect(program.name == "game.EXE in “Old Games”")
        #expect(program.gameFolder?.lastPathComponent == "The Game")
        for path in ["/Games/game.exe", "/Games/game", "/Games/Bottles/game.exe", "/Games/readme.txt"] {
            #expect(GameProgram(at: URL(filePath: path)) == nil)
        }
    }

    @Test("A choice is kept as it is")
    func keeping() throws {
        for program in [GameProgram.app(path: "/A.app"), .bottled(path: "/B/game.exe", bottle: "B")] {
            #expect(try JSONDecoder().decode(GameProgram.self, from: JSONEncoder().encode(program)) == program)
        }
    }

    @Test("A program in a bottle is started in its folder")
    func bottleWords() {
        let words = BottledGame.words(
            for: URL(filePath: Self.drive + "/The Game/game.exe"), in: "Old Games", arguments: ["+devmap", "my room"])
        #expect(
            words == [
                "--bottle", "Old Games", "--workdir", Self.drive + "/The Game/", Self.drive + "/The Game/game.exe",
                "+devmap", "my room",
            ])
    }

    @Test("A program that runs already is known by its Windows path")
    func running() {
        let program = URL(filePath: Self.drive + "/The Game/game.exe")
        let isRunning = "/sbin/launchd\nC:\\THE GAME\\game.exe +set a 1\n"
        #expect(BottledGame.isListed(program, in: isRunning))
        #expect(!BottledGame.isListed(program, in: "/sbin/launchd\nvi C:\\The Game\\game.exe\nC:\\game.exe\n"))
    }

    @Test("A bottle is run by the CrossOver it belongs to, and not by a newer one that would change it")
    func versions() throws {
        let versions = ["27.0.0.41428", "26.3.0.39832", "9.1.0.1"]
        #expect(BottledGame.bestVersion(for: "26.3.0.39832", of: versions) == 1)
        #expect(BottledGame.bestVersion(for: "27.0.0.41428", of: versions) == 0)
        #expect(BottledGame.bestVersion(for: "26.4.0.0", of: versions) == 0)
        #expect(BottledGame.bestVersion(for: "28.0", of: versions) == 0)
        #expect(BottledGame.bestVersion(for: nil, of: versions) == 2)
        #expect(BottledGame.bestVersion(for: "26.3.0.39832", of: []) == nil)

        let workspace = try TemporaryWorkspace()
        let text = ";; \"Version\" = \"1\"\n[Bottle]\n\"Version\" = \"26.3.0.39832\"\n"
        try workspace.write(Data(text.utf8), to: "Bottles/Old/cxbottle.conf")
        let game = workspace.root.appending(path: "Bottles/Old/drive_c/The Game/game.exe")
        #expect(BottledGame.bottleVersion(of: game) == "26.3.0.39832")
        #expect(BottledGame.bottleVersion(of: workspace.root.appending(path: "Bottles/New/drive_c/game.exe")) == nil)
    }

    @Test("The starter's last words say why nothing ran")
    func reasons() {
        #expect(BottledGame.reason(in: "a\nno such bottle\n \n", status: 1) == "no such bottle")
        #expect(BottledGame.reason(in: "", status: 3) == "CrossOver ended at once, with status 3.")
    }

    /// A game that ends when it is asked to, or doesn't.
    @MainActor
    private final class FakeGame: RunningGame {
        let name = "Game"
        var isRunning = true

        /// How often it was asked to quit.
        var requests = 0

        /// Whether it does as it is asked.
        let isPolite: Bool

        init(isPolite: Bool) { self.isPolite = isPolite }

        func quit() async {
            requests += 1
            isRunning = !isPolite
        }
    }

    @Test("The last game is asked to quit once, and one that doesn't is in the way")
    @MainActor
    func ending() async throws {
        let polite = FakeGame(isPolite: true)
        let launcher = GameLauncher(after: polite, patience: .milliseconds(100))
        try await launcher.endLast()
        try await launcher.endLast()
        #expect(polite.requests == 1)
        let rude = FakeGame(isPolite: false)
        await #expect(throws: GameLaunchError.stillRunning("Game")) {
            try await GameLauncher(after: rude, patience: .milliseconds(100)).endLast()
        }
        #expect(rude.isRunning && rude.requests == 1)
    }

    @Test("A game that is gone isn't started")
    @MainActor
    func missing() async {
        await #expect(throws: GameLaunchError.missing("Gone")) {
            _ = try await GameLauncher().start(.app(path: "/Applications/Gone.app"), arguments: [])
        }
    }
}
