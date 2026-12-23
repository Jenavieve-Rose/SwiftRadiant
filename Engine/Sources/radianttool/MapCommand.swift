// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantEditor
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap

/// `radianttool map`: what is in a map source, and proof that it can be edited safely.
///
/// ```
/// radianttool map info --game quake3 mymap.map
/// radianttool map check --game quake2 ~/Games/Quake2/baseq2/maps
/// ```
enum MapCommand {
    /// The usage text.
    private static let usage = """
        usage: radianttool map info --game <game> <file.map>
               radianttool map check --game <game> <file.map | folder> …
        games: \(GameID.allCases.map(\.rawValue).joined(separator: ", "))
        """

    /// Runs the command.
    ///
    /// - Parameter arguments: The words after `map`.
    /// - Returns: The exit status: 0 on success, 1 when a map can't be read or saved unchanged, 2 for a bad command
    ///   line.
    static func run(_ arguments: [String]) async -> Int32 {
        do {
            let (profile, paths) = try parse(arguments.dropFirst())
            switch arguments.first {
            case "info":
                guard paths.count == 1 else { throw UsageError("info needs one map") }
                describe(try await EditorSession.open(URL(filePath: paths[0]), profile: profile).document)
                return 0
            case "check": return await check(try maps(at: paths), profile.map)
            default: throw UsageError("map needs info or check")
            }
        } catch let error as UsageError {
            return fail("\(error.message)\n\(usage)", status: 2)
        } catch {
            return fail("\(error)", status: 1)
        }
    }

    /// Reads the command line.
    ///
    /// - Parameter arguments: The words after `info` or `check`.
    /// - Returns: The game's profile and the paths.
    /// - Throws: ``UsageError`` for an unknown switch, or when the game or the paths are missing.
    private static func parse(_ arguments: ArraySlice<String>) throws(UsageError) -> (GameProfile, [String]) {
        var game: GameID?
        var paths: [String] = []
        var rest = arguments
        while let argument = rest.popFirst() {
            if argument == "--game" {
                guard let value = rest.popFirst() else { throw UsageError("--game needs a value") }
                guard let known = GameID(rawValue: value) else { throw UsageError("no game is named \(value)") }
                game = known
            } else if argument.hasPrefix("-") {
                throw UsageError("unknown switch \(argument)")
            } else {
                paths.append(argument)
            }
        }
        guard let game else { throw UsageError("no game given") }
        guard !paths.isEmpty else { throw UsageError("no map given") }
        return (.profile(for: game), paths)
    }

    /// Finds the maps that the command line names.
    ///
    /// - Parameter paths: Files, and folders whose maps are all meant.
    /// - Returns: The maps' files.
    /// - Throws: ``UsageError`` for a path that leads to nothing, or when no map is found.
    private static func maps(at paths: [String]) throws(UsageError) -> [URL] {
        var maps: [URL] = []
        for path in paths {
            let url = URL(filePath: path).resolvingSymlinksInPath()
            let root = url.path(percentEncoded: false)
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: root) else {
                throw UsageError("nothing is at \(path)")
            }
            guard attributes[.type] as? FileAttributeType == .typeDirectory else {
                maps.append(url)
                continue
            }
            let names = FileManager.default.enumerator(atPath: root)?.compactMap { $0 as? String } ?? []
            maps += names.filter { $0.lowercased().hasSuffix(".map") }.sorted().map { url.appending(path: $0) }
        }
        guard !maps.isEmpty else { throw UsageError("no map is in \(paths.joined(separator: ", "))") }
        return maps
    }

    /// Checks that maps would be saved byte for byte, and names those with brushes that enclose no space.
    ///
    /// Nothing is written. Broken brushes are the map's own and don't make the check fail.
    ///
    /// - Parameters:
    ///   - maps: The maps' files.
    ///   - dialect: What their game accepts.
    /// - Returns: 0 if all would be; otherwise, 1.
    private static func check(_ maps: [URL], _ dialect: MapDialect) async -> Int32 {
        var failures = 0
        for map in maps {
            do {
                let bytes = Array(try Data(contentsOf: map))
                let document = try MapDocument(bytes: bytes, file: map.lastPathComponent, dialect: dialect)
                let broken = brokenBrushes(in: document)
                if broken > 0 {
                    print("\(map.lastPathComponent): \(broken) broken \(broken == 1 ? "brush" : "brushes")")
                }
                if document.bytes == bytes { continue }
                _ = fail("\(map.lastPathComponent) would be saved with other bytes", status: 1)
            } catch {
                _ = fail("\(error)", status: 1)
            }
            failures += 1
        }
        print("\(maps.count) maps: \(maps.count - failures) are saved byte for byte, \(failures) are not")
        return failures == 0 ? 0 : 1
    }

    /// Counts the brushes that enclose no space or go on forever.
    ///
    /// - Parameter document: The map.
    /// - Returns: The number.
    private static func brokenBrushes(in document: MapDocument) -> Int {
        document.entities.flatMap(\.primitives).count { primitive in
            guard case .brush(let brush) = primitive else { return false }
            return BrushShape(brush, dialect: document.dialect).problem != nil
        }
    }

    /// Prints what is in a map.
    ///
    /// - Parameter document: The map.
    private static func describe(_ document: MapDocument) {
        let primitives = document.entities.flatMap(\.primitives)
        var counts = (brushes: 0, faces: 0, patches: 0)
        var blocks: [String: Int] = [:]
        for primitive in primitives {
            switch primitive {
            case .brush(let brush):
                counts.brushes += 1
                counts.faces += brush.faces.count
            case .patch: counts.patches += 1
            case .unknown(let block): blocks[block.keyword, default: 0] += 1
            }
        }
        let isKnown = document.dialect.formats.contains(document.format)
        print("format: \(document.format.rawValue)\(isKnown ? "" : ", which the game's compiler doesn't read")")
        print("\(counts.brushes) brushes with \(counts.faces) faces, \(counts.patches) patches")
        for (keyword, count) in blocks.sorted(by: { $0.key < $1.key }) {
            print("\(count) \(keyword) blocks, which are kept but can't be edited")
        }
        let layers = document.layers
        if layers.count > 1 { print("layers: \(layers.map(\.name).joined(separator: ", "))") }
        if !document.groups.isEmpty { print("\(document.groups.count) groups") }
        let classes = Dictionary(grouping: document.entities, by: \.className).mapValues(\.count)
        print("\(document.entities.count) entities:")
        for (name, count) in classes.sorted(by: { ($1.value, $0.key) < ($0.value, $1.key) }) {
            print("  \(count) \(name.isEmpty ? "(no classname)" : name)")
        }
    }

    /// Prints an error and returns the status.
    ///
    /// - Parameters:
    ///   - message: The message.
    ///   - status: The exit status.
    /// - Returns: `status`.
    private static func fail(_ message: String, status: Int32) -> Int32 {
        FileHandle.standardError.write(Data("radianttool map: \(message)\n".utf8))
        return status
    }
}
