// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFileSystem
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantModels

/// Every model file of the installed games decodes, in every pak and loose folder, or is listed here by name.
///
/// A file in two archives counts twice.
@Suite("Retail still models", .tags(.retailData))
struct StillRetailTests {
    /// The files that don't decode, by game path in lower case, with words from their error.
    private static let knownFailures: [String: String] = [
        // Two of the 2021 release's boxes are in the larger BSP2 format.
        "maps/bmodel/b_shot2.bsp": "BSP2, not version 29",
        "maps/bmodel/b_splash.bsp": "BSP2, not version 29",
    ]

    /// What a run over one format found.
    struct Tally {
        /// Files that gave a model.
        var loaded = 0
        /// Models with no surface to draw.
        var empty = 0
        /// Triangles whose winding agrees with their normals, and all that have an area.
        var turns = (front: 0, all: 0)
        /// The files that failed, one line each.
        var failures: [String] = []
        /// Failures that ``StillRetailTests/knownFailures`` doesn't list.
        var unexpected: [String] = []

        /// Adds one file's result.
        mutating func add(_ result: Result<StillModel, MalformedDataError>, path: String, place: String) {
            switch result {
            case .success(let model):
                loaded += 1
                if model.surfaces.allSatisfy(\.indices.isEmpty) { empty += 1 }
                for surface in model.surfaces { count(surface) }
            case .failure(let error):
                let line = "\(place): \(path): \(error.reason)"
                failures.append(line)
                if StillRetailTests.knownFailures[path.lowercased()].map(error.reason.contains) != true {
                    unexpected.append(line)
                }
            }
        }

        /// Counts the triangles wound counter-clockwise seen from where their normals point.
        private mutating func count(_ surface: StillModel.Surface) {
            for start in stride(from: 0, to: surface.indices.count, by: 3) {
                let corners = (0..<3).map { surface.vertices[Int(surface.indices[start + $0])] }
                let a = corners[1].position - corners[0].position
                let b = corners[2].position - corners[0].position
                let cross = Vector3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
                let side = cross.dot(corners[0].normal + corners[1].normal + corners[2].normal)
                guard side != 0 else { continue }
                turns.all += 1
                if side > 0 { turns.front += 1 }
            }
        }

        /// Prints the counts and checks them.
        ///
        /// - Parameters:
        ///   - format: The format's name.
        ///   - facing: The least share of triangles whose winding must agree with their normals.
        func report(_ format: String, facing: Double = 0.9) {
            print(
                "STILL \(format): \(loaded) loaded (\(empty) with no triangles), \(failures.count) failed, "
                    + "\(turns.front) of \(turns.all) triangles face their normals")
            for line in failures { print("STILL \(format) failed: \(line)") }
            #expect(unexpected == [])
            #expect(loaded > 0)
            #expect(Double(turns.front) > Double(turns.all) * facing)
        }
    }

    /// The paks and the loose files under a game's folder.
    private static func files(of game: InstalledGame) -> [URL] {
        guard let root = game.directory,
            let walk = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        else { return [] }
        return walk.compactMap { $0 as? URL }.sorted { $0.path < $1.path }
    }

    /// Decodes every file that `wanted` picks, loose or in an archive.
    private static func sweep(
        _ games: [InstalledGame], wanted: (String) -> Bool,
        decode: ([UInt8], String) throws(MalformedDataError) -> StillModel
    ) throws -> Tally {
        var tally = Tally()
        for game in games {
            for url in files(of: game) {
                let place =
                    "\(game.rawValue)/\(url.deletingLastPathComponent().lastPathComponent)/"
                    + url.lastPathComponent
                for (path, bytes) in try entries(of: url, wanted: wanted) {
                    let result = Result { () throws(MalformedDataError) in try decode(bytes, path) }
                    tally.add(result, path: path, place: place)
                }
            }
        }
        return tally
    }

    /// The wanted files in one file of a game's folder: itself, or those in it when it is an archive.
    private static func entries(of url: URL, wanted: (String) -> Bool) throws -> [(String, [UInt8])] {
        let name = url.lastPathComponent
        switch url.pathExtension.lowercased() {
        case "pak":
            let pak = try PackArchive(at: url, name: name)
            return try pak.entries.filter { wanted($0.name.lowercased()) }.map { ($0.name, try pak.contents(of: $0)) }
        case "pk3":
            let zip = try ZipArchive(at: url, name: name)
            return try zip.entries.filter { wanted($0.name.lowercased()) }.map { ($0.name, try zip.contents(of: $0)) }
        default:
            let parts = url.pathComponents.suffix(3).joined(separator: "/")
            return wanted(parts.lowercased()) ? [(parts, [UInt8](try Data(contentsOf: url)))] : []
        }
    }

    /// The games of the Quake engine.
    private static let quakes: [InstalledGame] = [.quake, .quakeRerelease]

    @Test("Every MDL", .enabled(if: InstalledGame.quake.directory != nil))
    func mdl() throws {
        try Self.sweep(Self.quakes, wanted: { $0.hasSuffix(".mdl") }) { bytes, path throws(MalformedDataError) in
            try StillModel(mdl: bytes, file: path)
        }.report("mdl")
    }

    @Test("Every item box", .enabled(if: InstalledGame.quake.directory != nil))
    func itemBoxes() throws {
        let isBox = { (path: String) in
            path.hasSuffix(".bsp") && path.split(separator: "/").last?.hasPrefix("b_") == true
        }
        try Self.sweep(Self.quakes, wanted: isBox) { bytes, path throws(MalformedDataError) in
            try StillModel(brushModel: bytes, file: path)
        }.report("b_*.bsp")
    }

    @Test("Every MD2", InstalledGame.quake2.enabled)
    func md2() throws {
        try Self.sweep([.quake2], wanted: { $0.hasSuffix(".md2") }) { bytes, path throws(MalformedDataError) in
            try StillModel(md2: bytes, file: path)
        }.report("md2")
    }

    @Test("Every MD3", InstalledGame.quake3.enabled)
    func md3() throws {
        try Self.sweep([.quake3], wanted: { $0.hasSuffix(".md3") }) { bytes, path throws(MalformedDataError) in
            try StillModel(md3: bytes, file: path)
        }.report("md3")
    }

    @Test("Every TIKI", RetailData.enabled)
    func tiki() throws {
        let folder = try #require(RetailData.directory?.resolvingSymlinksInPath())
        let files = try GameFiles(folders: GameFolders(gameFolder: folder))
        let names = files.records(endingIn: [".tik"]).map(\.path)
        let results = ParallelStage.mapNow(names, isParallel: true) {
            name -> (model: Result<StillModel, MalformedDataError>, isSkeletal: Bool) in
            var messages: [String] = []
            let reader = { (path: String) in (try? files.contents(of: path)) ?? nil }
            guard let model = TikiModel(named: name, reader: reader, log: { messages.append($0) }) else {
                let reason = messages.joined(separator: "; ")
                return (.failure(MalformedDataError(file: name, offset: 0, reason: reason)), false)
            }
            return (Result { () throws(MalformedDataError) in try StillModel(tiki: model) }, model.isSkeletal)
        }
        var (vertexMeshes, skeletal) = (Tally(), Tally())
        for (name, result) in zip(names, results) {
            if result.isSkeletal {
                skeletal.add(result.model, path: name, place: "fakk")
            } else {
                vertexMeshes.add(result.model, path: name, place: "fakk")
            }
        }
        vertexMeshes.report("tik, vertex-animated or not loaded")
        // Turned with their bones, the files' own normals agree with only 0.6 to 0.75 of the triangles.
        skeletal.report("tik, skeletal", facing: 0.95)
    }
}
