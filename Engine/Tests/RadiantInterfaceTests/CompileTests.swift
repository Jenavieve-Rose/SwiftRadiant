// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantCompile
import RadiantEditor
import RadiantGames
import RadiantMap
import RadiantRenderer
import RadiantTestSupport
import Testing

@testable import RadiantInterface

/// Compiling in the map's window, into a copy of the game's folder that holds links to its archives.
@Suite("Compiling in the window", .tags(.retailData), InstalledGame.fakk2.enabled)
@MainActor
struct CompileTests {
    @Test("A map is compiled into the game's folder, and an edit makes the compile an old one")
    func compile() async throws {
        let window = try await CompileWindow.open()
        let (model, compile, session) = (window.model, try window.compile, try window.session)
        #expect(await model.compile())
        #expect(model.panels.showsCompile && !compile.isRunning && compile.outcome == .finished)
        #expect(try Data(contentsOf: window.output).starts(with: Data("FAKK".utf8)))
        #expect(compile.messages.map(\.text) == ["No leaks"])
        #expect(
            compile.profile.stages.allSatisfy { if case .finished = compile.stages[$0.kind] { true } else { false } })
        #expect(compile.compiledVersion == session.settledVersion && !session.needsSaving)
        #expect(try #require(model.map?.scene).portals.isEmpty == false)
        try session.edit("Add") { document throws(MapEditError) in
            try document.addEntity(.init(pairs: [.init(key: "classname", value: "light")]))
        }
        #expect(compile.compiledVersion != session.settledVersion)
        // The file is the app's now, so nothing is asked.
        #expect(await model.compile())
    }

    @Test("A file of someone else stays unless the mapper says otherwise")
    func replacing() async throws {
        let window = try await CompileWindow.open()
        let (model, compile) = (window.model, try window.compile)
        try FileManager.default.createDirectory(
            at: window.output.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: window.output)
        for goesOn in [false, true] {
            let work = Task { await model.compile() }
            try await wait { compile.question != nil }
            #expect(compile.question == .replaces("room.bsp"))
            compile.answer(goesOn)
            #expect(await work.value == goesOn)
            #expect(try Data(contentsOf: window.output) == Data("mine".utf8) || goesOn)
        }
        #expect(try Data(contentsOf: window.output).starts(with: Data("FAKK".utf8)))
    }

    @Test("A file that someone else puts there during the compile isn't replaced without a question")
    func replacingMeanwhile() async throws {
        let window = try await CompileWindow.open()
        let (model, compile) = (window.model, try window.compile)
        let work = Task { await model.compile() }
        try await wait { compile.isRunning }
        try window.workspace.write(Data("mine".utf8), to: "Game/fakk/maps/room.bsp")
        try await wait { compile.question != nil }
        #expect(compile.question == .replaces("room.bsp"))
        compile.answer(false)
        #expect(await !work.value)
        #expect(try Data(contentsOf: window.output) == Data("mine".utf8))
    }

    @Test("A game's folder that was moved is reported, and not made again")
    func movedGame() async throws {
        let window = try await CompileWindow.open()
        let folder = window.workspace.root.appending(path: "Game")
        try FileManager.default.moveItem(at: folder, to: window.workspace.root.appending(path: "Elsewhere"))
        #expect(await !window.model.compile())
        let compile = try window.compile
        #expect(compile.outcome == .failed)
        #expect(compile.messages.last?.text.hasPrefix("room.bsp can’t be written") == true)
        #expect(!FileManager.default.fileExists(atPath: folder.path()))
    }

    @Test("Stop during the question or the compile leaves the game's folder as it was")
    func stopping() async throws {
        let window = try await CompileWindow.open()
        let (model, compile) = (window.model, try window.compile)
        let work = Task { await model.compile() }
        try await wait { compile.isRunning }
        #expect(await !model.compile(), "Only one runs at a time")
        compile.stop()
        #expect(await !work.value)
        #expect(!compile.isRunning && !FileManager.default.fileExists(atPath: window.output.path()))
        #expect(compile.outcome == .stopped)
        #expect(await model.compile(), "The next one isn't stopped")
    }

    @Test("Stop holds in the moment before the first stage, when there is nothing to cancel yet")
    func stoppingEarly() async throws {
        let window = try await CompileWindow.open()
        let (compile, map) = (try window.compile, try #require(window.model.map))
        let request = CompileRequest(
            game: .fakk2, map: map.session.document.bytes, name: "room.map", files: map.files,
            settings: compile.settings)
        #expect(compile.begin())
        compile.stop()
        let result = await compile.compile(request)
        #expect(throws: MapCompileError.stopped) { try result.get() }
        compile.finish(.stopped)
        #expect(compile.begin() && !compile.isStopped, "The next compile isn't stopped")
    }

    @Test("A leak keeps the last map, is the first issue, and can be followed through the hole")
    func leak() async throws {
        let window = try await CompileWindow.open()
        let (model, compile, session) = (window.model, try window.compile, try window.session)
        let scene = try #require(model.map?.scene)
        #expect(await model.compile())
        let sound = try Data(contentsOf: window.output)
        let ceiling = try #require(session.document.world?.brushes.last)
        try session.edit("Delete") { document throws(MapEditError) in try document.remove([ceiling.id]) }
        #expect(await !model.compile())
        #expect(compile.outcome == .leaked && scene.portals.isEmpty)
        #expect(try Data(contentsOf: window.output) == sound)
        let leak = try #require(scene.leak)
        #expect(leak.points.first == [64, 64, 32] && leak.entity == session.document.entities[1].id)
        #expect(leak.points.contains { $0.z > 127 && $0.x > 0 && $0.x < 256 && $0.y > 0 && $0.y < 256 })
        #expect(scene.guides.map(\.strength) == [1])

        model.show(try #require(compile.messages.first))
        #expect(scene.leakPoint == 0 && model.state.camera.position == leak.points[0])
        model.goToLeakPoint(1)
        #expect(model.state.camera.position == leak.points[1])
        for _ in leak.points { model.goToLeakPoint(1) }
        #expect(scene.leakPoint == leak.points.count - 1, "It ends at the outside")

        let files = try #require(model.map?.files)
        let following = Task { await scene.followIssues(files: files) }
        defer { following.cancel() }
        scene.progress = nil
        try await wait { scene.issues.isReady }
        #expect(scene.issues.rows.first?.kind == .leak)
        #expect(scene.issues.rows.dropFirst().first?.title == "From info_player_start")
        session.undo()
        #expect(scene.guides.map(\.strength) == [0.4], "The trail is of an older map")
        #expect(await model.compile())
        #expect(scene.leak == nil && scene.leakPoint == nil)
        try await wait { scene.issues.rows.allSatisfy { $0.kind != .leak } }
    }

    @Test("An app plays the map in the game's folder, with the script that is beside the map")
    func playWithApp() async throws {
        let window = try await CompileWindow.open()
        let (model, map) = (window.model, try #require(window.model.map))
        try window.workspace.write(Data("main:\nend\n".utf8), to: "room.scr")
        #expect(await model.compile())
        #expect(map.compile.isCurrent(map.session.settledVersion))
        let words = try #require(try await model.prepare(map, for: .app(path: "/Applications/Game.app")))
        #expect(words.suffix(2) == ["+devmap", "room"] && words.starts(with: ["+set", "fs_basepath"]))
        let variable = try #require(words.firstIndex(of: "sv_editorFile"))
        #expect(FileManager.default.fileExists(atPath: words[variable + 1]), "The game gets a file of changes")
        map.link.end()
        #expect(!FileManager.default.fileExists(atPath: words[variable + 1]))
        let script = window.output.deletingPathExtension().appendingPathExtension("scr")
        #expect(try Data(contentsOf: script) == Data("main:\nend\n".utf8))
        map.compile.settings.choice = .quick
        #expect(!map.compile.isCurrent(map.session.settledVersion), "Other settings need another compile")
    }

    @Test("A program in a bottle gets the map in its own folder, and a file of someone else stays")
    func playInBottle() async throws {
        let window = try await CompileWindow.open()
        let (model, map) = (window.model, try #require(window.model.map))
        #expect(await model.compile())
        let drive = window.workspace.root.appending(path: "Bottles/Old/drive_c")
        try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        let game = drive.appending(path: "The Game")
        try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
        let base = window.workspace.root.appending(path: "Game/fakk")
        try FileManager.default.copyItem(at: base, to: game.appending(path: "fakk"))
        let output = game.appending(path: "fakk/maps/room.bsp")
        try Data("mine".utf8).write(to: output)
        let program = try #require(GameProgram(at: game.appending(path: "game.exe")))
        for goesOn in [false, true] {
            let work = Task { try await model.prepare(map, for: program) }
            try await wait { map.compile.question != nil }
            #expect(map.compile.question == .replaces("room.bsp", bottle: "Old"))
            map.compile.answer(goesOn)
            #expect(try await work.value == (goesOn ? ["+set", "sv_pure", "0", "+devmap", "room"] : nil))
            #expect(try Data(contentsOf: output) == (goesOn ? Data(contentsOf: window.output) : Data("mine".utf8)))
        }
    }

    @Test("A map keeps its settings, and a changed set of options becomes the mapper's own")
    func settings() throws {
        let defaults = try #require(UserDefaults(suiteName: "CompileTests-\(UUID().uuidString)"))
        let memory = CompileMemory(defaults: defaults)
        let map = URL(filePath: "/maps/room.map")
        #expect(memory[settingsOf: map] == CompileSettings())
        memory[settingsOf: map].choice = .quick
        memory[settingsOf: map].set(.on, for: "-nolight", of: .light, in: .profile(for: .fakk2))
        let again = CompileMemory(defaults: defaults)[settingsOf: map]
        #expect(again.choice == .custom)
        #expect(again.words(for: .profile(for: .fakk2)) == ["-fastvis", "-nolight", "-noextra"])
        #expect(CompileMemory(defaults: defaults)[settingsOf: URL(filePath: "/maps/hall.map")] == CompileSettings())
    }

    @Test(
        "A stage's time says so when it was less than a second",
        arguments: [
            (Duration.milliseconds(3), "< 1s"), (.milliseconds(1_065), "1s"), (.seconds(50), "50s"),
            (.seconds(125), "2m 5s"),
        ])
    func stageTime(time: Duration, words: String) {
        #expect(time.stageText.replacing("\u{202F}", with: " ").replacing("\u{A0}", with: " ") == words)
    }
}
