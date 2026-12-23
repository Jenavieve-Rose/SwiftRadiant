// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Foundation
import ImageIO
import RadiantEntities
import RadiantFileSystem
import RadiantFoundation
import RadiantGames
import RadiantImages
import UniformTypeIdentifiers

/// `radianttool list`, `texture` and `entities`: what the app reads from a game's folder, without the app.
///
/// ```
/// radianttool list --game quake2 -data ~/Games/Quake2 maps/ .bsp
/// radianttool texture --game quake2 -data ~/Games/Quake2 e1u1/floor1_3 -o floor.png
/// radianttool entities --game quake2 -data ~/Games/Quake2 -addon rogue func_plat2
/// ```
enum GameCommand: String, CaseIterable {
    /// Lists files, with the place each one is read from.
    case list

    /// Lists textures, describes one, or decodes them all.
    case texture

    /// Lists entity classes, or describes one.
    case entities

    /// The usage text.
    private var usage: String {
        let words =
            switch self {
            case .list: "[<start of path>] [<.ending>]"
            case .texture: "[<name> [-o out.png] | -check]"
            case .entities: "[<class>]\n       radianttool entities <file.def | file.fgd | source file>"
            }
        return """
            usage: radianttool \(rawValue) --game <game> -data <folder> [-addon <folder>] \(words)
            games: \(GameID.allCases.map(\.rawValue).joined(separator: ", "))
            """
    }

    /// What the command line asked for.
    private struct Request {
        /// The game.
        var game: GameID?
        /// The folder the game is in.
        var data: URL?
        /// The folder name of the add-on to search first, or `nil`.
        var addOn: String?
        /// The file to write.
        var output: URL?
        /// Whether to decode every texture.
        var checksAll = false
        /// The words that aren't switches.
        var words: [String] = []
    }

    /// A game that is open: its profile, its files and its add-on.
    private struct OpenGame {
        /// The game's profile.
        let profile: GameProfile
        /// The add-on that is searched first, or `nil`.
        let addOn: AddOn?
        /// The files.
        let files: GameFiles
    }

    /// Runs the command.
    ///
    /// - Parameter arguments: The words after the command.
    /// - Returns: The exit status: 0 on success, 1 when something is wrong with the data, 2 for a bad command line.
    func run(_ arguments: [String]) -> Int32 {
        do {
            let request = try parse(arguments)
            if self == .entities, request.game == nil, let path = request.words.first {
                return try describe(EntityCatalog([Self.entityFile(at: path)]), nil)
            }
            let game = try open(request)
            switch self {
            case .list: return list(game, request.words)
            case .texture: return try texture(game, request)
            case .entities:
                let catalog = try EntityCatalog(profile: game.profile, addOn: game.addOn, files: game.files)
                return try describe(catalog, request.words.first)
            }
        } catch let error as UsageError {
            return fail("\(error.message)\n\(usage)", status: 2)
        } catch let error as GameFolderProblem {
            return fail(error.explanation, status: 1)
        } catch {
            return fail("\(error)", status: 1)
        }
    }

    /// Reads the command line.
    ///
    /// - Parameter arguments: The words after the command.
    /// - Returns: The request.
    /// - Throws: ``UsageError`` for a switch the command doesn't know or a missing value.
    private func parse(_ arguments: [String]) throws(UsageError) -> Request {
        var request = Request()
        var rest = arguments[...]
        while let argument = rest.popFirst() {
            switch argument {
            case "-check" where self == .texture: request.checksAll = true
            case "--game", "-data", "-addon", "-o":
                guard let value = rest.popFirst() else { throw UsageError("\(argument) needs a value") }
                switch argument {
                case "--game":
                    guard let game = GameID(rawValue: value) else { throw UsageError("no game is named \(value)") }
                    request.game = game
                case "-data": request.data = URL(filePath: value, directoryHint: .isDirectory)
                case "-addon": request.addOn = value
                default: request.output = URL(filePath: value)
                }
            case _ where argument.hasPrefix("-"): throw UsageError("unknown switch \(argument)")
            default: request.words.append(argument)
            }
        }
        return request
    }

    /// Checks the game's folder and mounts its files.
    ///
    /// - Parameter request: What the command line asked for.
    /// - Returns: The open game.
    /// - Throws: ``UsageError`` when the game, its folder or the add-on is missing, or the folder's problem.
    private func open(_ request: Request) throws -> OpenGame {
        guard let game = request.game else { throw UsageError("no game given") }
        guard let data = request.data else { throw UsageError("no folder given") }
        let profile = GameProfile.profile(for: game)
        let installation = try GameInstallation(of: profile, at: data)
        let addOn = installation.addOns.first { $0.folder == request.addOn }
        if let name = request.addOn, addOn == nil {
            let known = installation.addOns.map(\.folder).joined(separator: ", ")
            throw UsageError("no add-on \(name); there are: \(known)")
        }
        return OpenGame(profile: profile, addOn: addOn, files: try installation.files(addOn: addOn))
    }

    /// Prints the files, one on each line with its size and place.
    ///
    /// - Parameters:
    ///   - game: The open game.
    ///   - words: The start and the ending of the paths to list. A word that begins with a dot is an ending.
    /// - Returns: The exit status.
    private func list(_ game: OpenGame, _ words: [String]) -> Int32 {
        for mount in game.files.mounts {
            print("# \(mount.path)\(mount.fileCount.map { ": \($0) files" } ?? "")")
        }
        let endings = words.filter { $0.hasPrefix(".") }.map { $0.lowercased() }
        let records = game.files.records(under: words.first { !$0.hasPrefix(".") } ?? "", endingIn: endings)
        for record in records { print("\(record.size)\t\(record.path)\t\(record.place)") }
        print("# \(records.count) files")
        return report(game.files.problems)
    }

    /// Prints the textures' names, or one texture's facts, or decodes them all.
    ///
    /// - Parameters:
    ///   - game: The open game.
    ///   - request: What the command line asked for.
    /// - Returns: The exit status, 1 when a texture doesn't decode.
    /// - Throws: ``UsageError`` for a name the game doesn't have, or the texture's error.
    private func texture(_ game: OpenGame, _ request: Request) throws -> Int32 {
        let library = try TextureLibrary(profile: game.profile, files: game.files)
        if request.checksAll {
            let results = ParallelStage.mapNow(library.names, isParallel: true) { name in
                Result { () throws(MalformedDataError) in try library.texture(named: name) != nil }
            }
            let failures = results.compactMap { if case .failure(let error) = $0 { error } else { nil } }
            let pictures = results.count { (try? $0.get()) == true }
            print("\(library.names.count) textures: \(pictures) decode, \(failures.count) are damaged")
            print("\(library.names.count - pictures - failures.count) shaders name no picture in the game")
            return report(library.problems + failures)
        }
        guard let name = request.words.first else {
            for name in library.names { print(name) }
            return report(library.problems)
        }
        guard let texture = try library.texture(named: name) else { throw UsageError("no texture \(name)") }
        print("\(texture.name): \(texture.width) by \(texture.height), from \(texture.source)")
        let flags = Self.names(game.profile.surfaceFlags, in: texture.surfaceFlags)
        let contents = Self.names(game.profile.contentFlags, in: texture.contentFlags)
        print("surface \(flags), contents \(contents), value \(texture.value)")
        if let output = request.output { try write(texture.image, to: output) }
        return 0
    }

    /// Returns the names of the flags that are set.
    ///
    /// - Parameters:
    ///   - flags: The game's flags.
    ///   - bits: The bits.
    /// - Returns: The names, or `none`.
    private static func names(_ flags: [FlagDefinition], in bits: UInt32) -> String {
        let names = flags.filter { $0.bits != 0 && bits & $0.bits == $0.bits }.map(\.name)
        return names.isEmpty ? "none" : names.joined(separator: " ")
    }

    /// Writes a picture as a PNG file.
    ///
    /// - Parameters:
    ///   - image: The picture.
    ///   - url: The file.
    /// - Throws: ``UsageError`` when the file can't be written.
    private func write(_ image: RGBAImage, to url: URL) throws(UsageError) {
        // Unsafe only for `decode`, a pointer in C, which is nil here.
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let provider = CGDataProvider(data: Data(image.pixels) as CFData),
            let picture = unsafe CGImage(
                width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: image.width * RGBAImage.bytesPerPixel, space: space, bitmapInfo: info,
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
            let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw UsageError("cannot write \(url.path(percentEncoded: false))") }
        CGImageDestinationAddImage(file, picture, nil)
        guard CGImageDestinationFinalize(file) else {
            throw UsageError("cannot write \(url.path(percentEncoded: false))")
        }
        print("wrote \(url.path(percentEncoded: false))")
    }

    /// Reads a file of entity descriptions from disk.
    ///
    /// - Parameter path: The file: an `.fgd` file, or anything with `QUAKED` comments in it.
    /// - Returns: What it describes.
    /// - Throws: A file error.
    private static func entityFile(at path: String) throws -> EntityFile {
        let bytes = [UInt8](try Data(contentsOf: URL(filePath: path)))
        return path.lowercased().hasSuffix(".fgd")
            ? FGDReader.read(bytes, file: path) : QuakedReader.read(bytes, file: path)
    }

    /// Prints the classes' names, or everything about one.
    ///
    /// - Parameters:
    ///   - catalog: The classes.
    ///   - name: The class to describe, or `nil` to list them.
    /// - Returns: The exit status.
    /// - Throws: ``UsageError`` for a class that nothing describes.
    private func describe(_ catalog: EntityCatalog, _ name: String?) throws(UsageError) -> Int32 {
        guard let name else {
            for entity in catalog.classes { print("\(entity.name)\t\(entity.source):\(entity.line)") }
            print("# \(catalog.classes.count) classes")
            for problem in catalog.problems { print("# \(problem)") }
            return 0
        }
        guard let entity = catalog[name] else { throw UsageError("no entity class \(name)") }
        print("\(entity.name), from \(entity.source):\(entity.line)")
        switch entity.shape {
        case .brush: print("made of brushes")
        case .point(let box): print("a point, from \(box.minimum) to \(box.maximum)")
        }
        if !entity.help.isEmpty { print(entity.help) }
        for flag in entity.flags { print("  flag \(flag.bit) \(flag.name): \(flag.help)") }
        for key in entity.keys {
            print("  key \(key.name): \(key.help)")
            for choice in key.choices { print("    \(choice.value) = \(choice.title)") }
        }
        return 0
    }

    /// Prints what is wrong with the game's files.
    ///
    /// - Parameter problems: The errors.
    /// - Returns: 1 if there are any; otherwise, 0.
    private func report(_ problems: [MalformedDataError]) -> Int32 {
        problems.reduce(0) { fail("\($1)", status: max($0, 1)) }
    }

    /// Prints an error and returns the status.
    ///
    /// - Parameters:
    ///   - message: The message.
    ///   - status: The exit status.
    /// - Returns: `status`.
    private func fail(_ message: String, status: Int32) -> Int32 {
        FileHandle.standardError.write(Data("radianttool \(rawValue): \(message)\n".utf8))
        return status
    }
}
