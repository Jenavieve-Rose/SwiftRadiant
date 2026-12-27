// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantCompile
import RadiantEditor
import RadiantGames

/// Why a map isn't played.
private struct PlayProblem: Error, CustomStringConvertible {
    /// What went wrong, and what to do.
    let description: String
}

/// Playing the map in the window.
extension MapWindowModel {
    /// Compiles the map if it changed since the last time, and starts the game in it.
    ///
    /// During a compile, the map is played when that has finished. While Play is under way, it does nothing.
    func play() async {
        guard let map, map.compile.isAvailable, !map.compile.isPlaying else { return }
        guard !map.compile.isRunning else {
            map.compile.playsWhenDone = true
            return
        }
        map.compile.isPlaying = true
        defer { map.compile.isPlaying = false }
        panels.finishEditing()
        guard let program = await program(for: map.session.profile) else { return }
        guard await hasCurrentCompile(of: map) else { return }
        do {
            guard let words = try await prepare(map, for: program) else { return map.link.discard() }
            let game = try await library.launcher.start(program, arguments: words)
            map.link.follow { game.isRunning }
        } catch {
            map.link.discard()
            playProblem = String(describing: error)
        }
    }

    /// Returns what the game is played with, after asking when nothing was chosen or it is gone.
    ///
    /// - Parameter profile: The game.
    /// - Returns: The app or the program, or `nil` when the mapper chose none.
    private func program(for profile: GameProfile) async -> GameProgram? {
        if let program = library[profile.id].program, program.exists { return program }
        // NSView's window is an unowned reference; the view is in its window while a command acts on it.
        let window = unsafe viewport?.window
        guard let url = await GameProgram.ask(for: profile, in: .applicationDirectory, over: window) else { return nil }
        let program = await library.chooseProgram(url, for: profile.id)
        if program == nil { playProblem = library[profile.id].programProblem }
        return program
    }

    /// Makes sure that the game has the map as it is now.
    ///
    /// A map that is edited while it compiles is compiled once more. Whoever goes on editing plays what that one made.
    ///
    /// - Parameter map: The open map.
    /// - Returns: `false` when it couldn't be compiled, or the compile was stopped.
    private func hasCurrentCompile(of map: OpenMap) async -> Bool {
        for _ in 0..<2 {
            // The file can also be another window's, of a map with the same name.
            if map.compile.isCurrent(map.session.settledVersion), let file = map.compile.compiledFile,
                output(of: map)?.current == file
            {
                return true
            }
            guard await compile(), !map.compile.isStopped else { return false }
        }
        return true
    }

    /// Returns where the map's compiled form is.
    ///
    /// - Parameter map: The open map.
    /// - Returns: The place, or `nil` for a map without a file or a game that isn't set up.
    private func output(of map: OpenMap) -> MapOutput? {
        guard let file = map.session.fileURL, let installation = library[map.session.profile.id].installation else {
            return nil
        }
        return MapOutput(map: Self.name(of: file), in: installation, addOn: map.addOn)
    }

    /// Puts what the game needs beside the compiled map, and makes its words.
    ///
    /// - Parameters:
    ///   - map: The open map, which is compiled.
    ///   - program: What the game is played with.
    /// - Returns: The words, or `nil` when the mapper decided against it.
    /// - Throws: An error that says what is wrong.
    func prepare(_ map: OpenMap, for program: GameProgram) async throws -> [String]? {
        let profile = map.session.profile
        guard let file = map.session.fileURL, let output = output(of: map),
            let game = library[profile.id].installation
        else { return nil }
        let name = Self.name(of: file)
        let (target, bottle) = try await target(of: program, profile: profile, game: game, addOn: map.addOn)
        let words = try words(for: map, name: name, in: game, isBottled: bottle != nil)
        var files = profile.files.mapCompanions.map { ending in
            (
                source: file.deletingPathExtension().appendingPathExtension(ending),
                output: MapOutput(map: name, in: target, addOn: map.addOn, ending: ending)
            )
        }
        files.append((output.file, MapOutput(map: name, in: target, addOn: map.addOn)))
        for (source, output) in files {
            guard try await bring(source, to: output, bottle: bottle, map) else { return nil }
        }
        return words
    }

    /// Returns the words to start a program with.
    ///
    /// - Parameters:
    ///   - map: The open map.
    ///   - name: The map's name.
    ///   - game: The game that is set up.
    ///   - isBottled: Whether the program is in a bottle.
    /// - Returns: The words.
    /// - Throws: ``PlayProblem`` when a name can't be given to the game.
    private func words(
        for map: OpenMap, name: String, in game: GameInstallation, isBottled: Bool
    ) throws -> [String] {
        let launch = map.session.profile.launch
        // Only an app can be one that takes changes.
        let changes = isBottled ? nil : try map.compile.live.map(map.link.prepare)
        let words =
            isBottled
            ? launch.arguments(map: name, addOn: map.addOn)
            : launch.arguments(map: name, in: game.folder, addOn: map.addOn, changes: changes)
        guard let words else {
            let marks = isBottled ? "a quotation mark or a plus sign" : "a quotation mark"
            throw PlayProblem(
                description: "The game can’t read a map or a folder with \(marks) in its name. Rename it.")
        }
        return words
    }

    /// Returns the copy of the game that a program plays.
    ///
    /// - Parameters:
    ///   - program: The program.
    ///   - profile: The game's profile.
    ///   - game: The game that is set up, which is an app's.
    ///   - addOn: The mission pack or mod, which a bottle must have too.
    /// - Returns: The copy, and the name of its bottle.
    /// - Throws: ``PlayProblem``.
    private func target(
        of program: GameProgram, profile: GameProfile, game: GameInstallation, addOn: AddOn?
    ) async throws -> (GameInstallation, bottle: String?) {
        guard case .bottled(_, let bottle) = program, let folder = program.gameFolder else { return (game, nil) }
        guard case .success(let target) = await GameLibrary.installation(of: profile.id, at: folder) else {
            throw PlayProblem(description: "The game’s files aren’t in the folder of \(program.name).")
        }
        if let addOn, !target.addOns.contains(where: { $0.folder == addOn.folder }) {
            throw PlayProblem(description: "“\(addOn.name)” isn’t in the bottle “\(bottle)”.")
        }
        return (target, bottle)
    }

    /// Copies a file to where the game finds it, unless it is there already.
    ///
    /// - Parameters:
    ///   - source: The file. When it doesn't exist, a copy that the app made before goes.
    ///   - output: The place.
    ///   - bottle: The bottle that the place is in, or `nil`.
    ///   - map: The open map.
    /// - Returns: `false` when the mapper doesn't want to replace a file of someone else.
    /// - Throws: An error that says what can't be read or written.
    private func bring(_ source: URL, to output: MapOutput, bottle: String?, _ map: OpenMap) async throws -> Bool {
        guard source.resolvingSymlinksInPath() != output.file.resolvingSymlinksInPath() else { return true }
        guard FileManager.default.fileExists(atPath: source.path(percentEncoded: false)) else {
            try output.deleteOwn(in: library.compiles.written)
            return true
        }
        let bytes = try await Self.bytes(of: source)
        if let there = try? await Self.bytes(of: output.file), there == bytes { return true }
        if output.owner(in: library.compiles.written) == .someoneElse {
            let question = CompileModel.Question.replaces(output.file.lastPathComponent, bottle: bottle)
            guard await map.compile.ask(question) else { return false }
        }
        library.compiles.written.add(try await Self.write(bytes, to: output))
        return true
    }

    /// Reads a file away from the main actor.
    ///
    /// - Parameter file: The file.
    /// - Returns: Its contents.
    /// - Throws: The system's error.
    @concurrent
    private nonisolated static func bytes(of file: URL) async throws -> [UInt8] { Array(try Data(contentsOf: file)) }

    /// Returns the name under which the game knows a map.
    ///
    /// - Parameter file: The map's file.
    /// - Returns: Its name without the extension.
    private static func name(of file: URL) -> String { file.deletingPathExtension().lastPathComponent }
}
