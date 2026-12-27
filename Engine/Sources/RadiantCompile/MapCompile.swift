// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantFileSystem
import RadiantFoundation
public import RadiantGames
public import RadiantMap
import RadiantTech3Compiler

/// A map to compile, as it was when the compile began.
public struct CompileRequest: Sendable {
    /// The game it is for.
    public let game: GameID

    /// The map's text.
    public let map: [UInt8]

    /// The map's file name, for messages.
    public let name: String

    /// The game's files, with those of the mod it is for.
    public let files: GameFiles

    /// How to compile it.
    public let settings: CompileSettings

    /// Creates a request.
    ///
    /// - Parameters:
    ///   - game: The game it is for.
    ///   - map: The map's text.
    ///   - name: The map's file name, for messages.
    ///   - files: The game's files, with those of the mod it is for.
    ///   - settings: How to compile it.
    public init(game: GameID, map: [UInt8], name: String, files: GameFiles, settings: CompileSettings) {
        (self.game, self.map, self.name, self.files, self.settings) = (game, map, name, files, settings)
    }
}

/// How far a stage of a compile is.
public struct CompileReport: Equatable, Sendable {
    /// The stage.
    public let stage: CompileStage.Kind

    /// The share that is done, from 0 to 1.
    public let fraction: Double
}

/// A finished compile.
public struct CompiledMap: Sendable {
    /// How long a stage took.
    public struct StageTime: Equatable, Sendable {
        /// The stage.
        public let stage: CompileStage.Kind

        /// How long it took.
        public let duration: Duration
    }

    /// The file for the game.
    public let bytes: [UInt8]

    /// The stages that ran, in order.
    public let times: [StageTime]

    /// The outlines of the openings between the parts of the map that can see each other.
    public let portals: [[SIMD3<Float>]]

    /// What the compiler had to say.
    public let messages: [CompileMessage]

    /// The entities as the game reads them, in its order.
    let entities: [CompiledEntity]

    /// All the entities as the text in the file.
    let entityText: String
}

/// Compiles a map with its game's compiler.
///
/// ```swift
/// guard MapCompile.isAvailable(for: game) else { return }
/// let map = try await MapCompile.run(request) { print($0.stage, $0.fraction) }
/// ```
public enum MapCompile {
    /// The compiler's names for the stages.
    private static let stages: [String: CompileStage.Kind] = [
        "geometry": .geometry, "vis": .visibility, "light": .light,
    ]

    /// Returns whether there is a compiler for a game.
    ///
    /// - Parameter game: The game.
    /// - Returns: `true` if there is one.
    public static func isAvailable(for game: GameID) -> Bool { game == .fakk2 }

    /// Compiles a map, away from the main thread.
    ///
    /// Cancelling the task stops it.
    ///
    /// - Parameters:
    ///   - request: The map.
    ///   - report: Receives the progress, one report at a time, from any thread. It must be quick.
    /// - Returns: The finished map.
    /// - Throws: ``MapCompileError`` when the map can't be compiled, when it leaks, or when stopped.
    @concurrent
    public static func run(
        _ request: CompileRequest, report: @escaping @Sendable (CompileReport) -> Void = { _ in }
    ) async throws(MapCompileError) -> CompiledMap {
        guard isAvailable(for: request.game) else { throw broken("there is no compiler for this game yet", request) }
        var options = MapCompileOptions()
        do { try options.apply(request.settings.words(for: .profile(for: request.game))) } catch {
            throw broken(error.message, request)
        }
        let (document, game) = try MapCompileError.reading { () throws(MalformedDataError) in
            (try MapSource(bytes: request.map, file: request.name), try GameShaders(files: request.files))
        }
        let monitor = WorkMonitor { progress in
            guard let stage = stages[progress.stage] else { return }
            report(CompileReport(stage: stage, fraction: progress.fraction))
        }
        let result = try await MapCompiler.compile(
            document: document, shaders: game.shaders, options: options, file: request.name, monitor: monitor)
        return CompiledMap(
            bytes: result.bsp.bytes(),
            times: result.timings.compactMap { time in
                stages[time.stage].map { CompiledMap.StageTime(stage: $0, duration: time.duration) }
            },
            portals: result.portals, messages: result.messages, entities: result.entities,
            entityText: result.bsp.entities)
    }

    /// Makes the error for a request that can't be begun.
    ///
    /// - Parameters:
    ///   - reason: Why not.
    ///   - request: The request.
    /// - Returns: The error.
    private static func broken(_ reason: String, _ request: CompileRequest) -> MapCompileError {
        .broken(MalformedDataError(file: request.name, offset: 0, reason: reason), entity: nil)
    }
}
