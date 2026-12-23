// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: main's switch parsing, id's q3map/bsp.c

import Foundation
import RadiantMap
import RadiantTech3Compiler

/// `radianttool compile`: compiles a `.map` into a BSP with visibility and light.
///
/// ```
/// radianttool compile --game fakk2 swamp1.map -o swamp1.bsp -fastvis -data ~/Games/fakk
/// ```
enum CompileCommand {
    /// The usage text.
    static let usage = """
        usage: radianttool compile --game <game> <path.map> [-o out.bsp] [-data <game folder>]
                                   [-fastvis | -oldvis | -novis] [-window n (32)]
                                   [-farplane n | -nofarplane] [-threads n]
                                   [-nolight] [-noextra] [-fixbugs]
                                   [-nodetail] [-nowater] [-fulldetail]
        games: \(CompileGame.allCases.map(\.rawValue).joined(separator: ", "))
        """

    /// What the command line asked for.
    struct Request {
        /// The map to compile.
        var map: URL
        /// Where to write the BSP.
        var output: URL
        /// The game folder with the shaders, or nil to look above the map.
        var data: URL?
        /// The compiler's switches.
        var options = MapCompileOptions()
    }

    /// Reads the command line.
    ///
    /// - Parameter arguments: The words after `compile`.
    /// - Returns: The request.
    /// - Throws: ``UsageError`` for a word the command doesn't know or a missing value.
    static func parse(_ arguments: [String]) throws(UsageError) -> Request {
        var request: Request?
        var output: URL?
        var data: URL?
        var game: CompileGame?
        var options = MapCompileOptions()
        var index = 0
        func value(for flag: String) throws(UsageError) -> String {
            index += 1
            guard index < arguments.count else { throw UsageError("\(flag) needs a value") }
            return arguments[index]
        }
        while index < arguments.count {
            let argument = arguments[index]
            switch argument {
            case "-o": output = URL(filePath: try value(for: argument))
            case "-data": data = URL(filePath: try value(for: argument), directoryHint: .isDirectory)
            case "--game":
                let name = try value(for: argument)
                game = CompileGame(rawValue: name)
                guard game != nil else { throw UsageError("no compiler for the game \(name)") }
            case "-window": options.visWindow = try count(argument, try value(for: argument))
            case "-threads": options.concurrency = try count(argument, try value(for: argument))
            case "-farplane":
                guard let distance = Float(try value(for: argument)), distance >= 0 else {
                    throw UsageError("-farplane needs a distance of 0 or more")
                }
                options.farplane = distance
            case _ where apply(argument, to: &options): break
            case _ where argument.hasPrefix("-"): throw UsageError("unknown switch \(argument)")
            default:
                guard request == nil else { throw UsageError("more than one map: \(argument)") }
                request = Request(map: URL(filePath: argument), output: URL(filePath: argument))
            }
            index += 1
        }
        guard game != nil else { throw UsageError("no game given") }
        guard var request else { throw UsageError("no map given") }
        request.output = output ?? request.map.deletingPathExtension().appendingPathExtension("bsp")
        request.data = data
        request.options = options
        return request
    }

    /// Applies a switch that takes no value.
    ///
    /// - Parameters:
    ///   - flag: The word.
    ///   - options: The options, changed.
    /// - Returns: Whether the word is such a switch.
    private static func apply(_ flag: String, to options: inout MapCompileOptions) -> Bool {
        switch flag {
        case "-fastvis": options.vis = .fast
        case "-novis": options.vis = .none
        case "-oldvis": options.visMethod = .portals
        case "-nofarplane": options.noFarplane = true
        case "-nolight": options.lights = false
        case "-noextra": options.extraSampling = false
        case "-fixbugs": options.fixesKnownBugs = true
        case "-nodetail": options.geometry.noDetail = true
        case "-nowater": options.geometry.noWater = true
        case "-fulldetail": options.geometry.fullDetail = true
        default: return false
        }
        return true
    }

    /// Reads a switch's whole number.
    ///
    /// - Parameters:
    ///   - flag: The switch.
    ///   - text: Its value.
    /// - Returns: The number.
    /// - Throws: ``UsageError`` when it isn't 1 or more.
    private static func count(_ flag: String, _ text: String) throws(UsageError) -> Int {
        guard let number = Int(text), number >= 1 else { throw UsageError("\(flag) needs a number of 1 or more") }
        return number
    }

    /// Finds the game folder above a map: the nearest parent that holds a `scripts` folder.
    ///
    /// - Parameter map: The map's location.
    /// - Returns: The folder, or nil when no parent has one.
    static func gameFolder(above map: URL) -> URL? {
        var folder = map.standardizedFileURL.resolvingSymlinksInPath().deletingLastPathComponent()
        while folder.path != "/" {
            if FileManager.default.fileExists(atPath: folder.appending(path: "scripts").path(percentEncoded: false)) {
                return folder
            }
            folder = folder.deletingLastPathComponent()
        }
        return nil
    }

    /// Runs the command.
    ///
    /// - Parameter arguments: The words after `compile`.
    /// - Returns: The exit status: 0 on success, 1 when the compile fails, 2 for a bad command line.
    static func run(_ arguments: [String]) async -> Int32 {
        let request: Request
        do {
            request = try parse(arguments)
        } catch {
            return fail("\(error.message)\n\(usage)", status: 2)
        }
        do {
            return try await compile(request)
        } catch {
            return fail("\(error)", status: 1)
        }
    }

    /// Compiles and writes the file, printing the stages as they finish.
    ///
    /// - Parameter request: What to compile.
    /// - Returns: The exit status.
    /// - Throws: The compiler's error, or a file error.
    private static func compile(_ request: Request) async throws -> Int32 {
        guard let bytes = try? Data(contentsOf: request.map) else {
            return fail("cannot read \(request.map.path(percentEncoded: false))", status: 1)
        }
        guard let folder = request.data ?? gameFolder(above: request.map) else {
            return fail("no game folder: give one with -data <game folder>", status: 1)
        }
        let name = request.map.lastPathComponent
        print("map \(name), game \(folder.path(percentEncoded: false))")
        let document = try MapDocument(bytes: [UInt8](bytes), file: name)
        let game = try GameShaders(folder: folder)
        print("\(game.shaderCount) shaders in \(game.scriptCount) scripts")
        let result = try await MapCompiler.compile(
            document: document, shaders: game.shaders, options: request.options, file: name)
        let bsp = result.bsp
        try Data(bsp.bytes()).write(to: request.output)
        for timing in result.timings { print("\(timing.stage): \(timing.duration)") }
        print(
            "\(bsp.surfaces.count) surfaces, \(bsp.leafs.count) leafs, \(bsp.nodes.count) nodes, "
                + "\(bsp.models.count) models, \(result.clusterCount) clusters, \(result.lightmapPages) lightmap pages")
        print("wrote \(request.output.path(percentEncoded: false))")
        return 0
    }

    /// Prints an error and returns the status.
    ///
    /// - Parameters:
    ///   - message: The message.
    ///   - status: The exit status.
    /// - Returns: `status`.
    private static func fail(_ message: String, status: Int32) -> Int32 {
        FileHandle.standardError.write(Data("radianttool compile: \(message)\n".utf8))
        return status
    }
}

/// A game `radianttool compile` has a compiler for, by the name `--game` takes.
///
/// Phase 1's game profiles replace it.
enum CompileGame: String, CaseIterable {
    /// Heavy Metal: F.A.K.K.².
    case fakk2
}

/// A command line the command can't use.
struct UsageError: Error {
    /// What is wrong.
    let message: String

    /// Creates the error.
    ///
    /// - Parameter message: What is wrong.
    init(_ message: String) { self.message = message }
}
