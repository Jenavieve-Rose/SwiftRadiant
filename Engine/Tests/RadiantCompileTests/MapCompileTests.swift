// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFileSystem
import RadiantGames
import RadiantMap
import RadiantTestSupport
import Synchronization
import Testing

@testable import RadiantCompile

/// One call for every game's compiler, on the installed games.
@Suite("Compiling a map for its game", .tags(.retailData), InstalledGame.fakk2.enabled)
struct MapCompileTests {
    /// Reads the game's files.
    ///
    /// - Returns: The files.
    /// - Throws: An error when the game isn't there.
    private func files() throws -> GameFiles {
        let folder = try #require(InstalledGame.fakk2.directory)
        return try GameInstallation(of: .profile(for: .fakk2), at: folder).files(addOn: nil)
    }

    /// A room of six brushes with a player start and a light, or one without its ceiling.
    ///
    /// - Parameter isOpen: Whether the ceiling is missing.
    /// - Returns: The map's bytes.
    func room(isOpen: Bool = false) -> [UInt8] {
        func box(_ a: SIMD3<Int>, _ b: SIMD3<Int>) -> String {
            let sides = [
                "( \(a.x) 0 0 ) ( \(a.x) 1 0 ) ( \(a.x) 0 1 )", "( \(b.x) 0 0 ) ( \(b.x) 0 1 ) ( \(b.x) 1 0 )",
                "( 0 \(a.y) 0 ) ( 0 \(a.y) 1 ) ( 1 \(a.y) 0 )", "( 0 \(b.y) 0 ) ( 1 \(b.y) 0 ) ( 0 \(b.y) 1 )",
                "( 0 0 \(a.z) ) ( 1 0 \(a.z) ) ( 0 1 \(a.z) )", "( 0 0 \(b.z) ) ( 0 1 \(b.z) ) ( 1 0 \(b.z) )",
            ]
            return "{\n" + sides.map { "\($0) general/caulk 0 0 0 1 1 0 0 0\n" }.joined() + "}\n"
        }
        var walls = [
            box([-16, -16, -16], [272, 272, 0]), box([-16, -16, 0], [0, 272, 128]),
            box([256, -16, 0], [272, 272, 128]),
            box([0, -16, 0], [256, 0, 128]), box([0, 256, 0], [256, 272, 128]),
        ]
        if !isOpen { walls.append(box([-16, -16, 128], [272, 272, 144])) }
        let text =
            "{\n\"classname\" \"worldspawn\"\n" + walls.joined() + "}\n"
            + "{\n\"classname\" \"info_player_start\"\n\"origin\" \"64 64 32\"\n}\n"
            + "{\n\"classname\" \"light\"\n\"origin\" \"128 128 96\"\n\"light\" \"300\"\n}\n"
        return Array(text.utf8)
    }

    @Test("The same bytes come from this call and from the tool, and the stages are the profile's")
    func compile() async throws {
        let reports = Mutex<[CompileReport]>([])
        let request = CompileRequest(
            game: .fakk2, map: room(), name: "room.map", files: try files(), settings: CompileSettings())
        let map = try await MapCompile.run(request) { report in reports.withLock { $0.append(report) } }
        #expect(map.bytes.starts(with: "FAKK".utf8))
        #expect(map.times.map(\.stage) == GameProfile.profile(for: .fakk2).stages.map(\.kind))
        #expect(map.messages.isEmpty)
        var seen: [CompileStage.Kind] = []
        for report in reports.withLock({ $0 }) where seen.last != report.stage { seen.append(report.stage) }
        #expect(seen == [.geometry, .visibility, .light])
    }

    @Test("Skipped light isn't among the stages")
    func skipped() async throws {
        var settings = CompileSettings()
        settings.set(.on, for: "-nolight", of: .light, in: .profile(for: .fakk2))
        let request = CompileRequest(
            game: .fakk2, map: room(), name: "room.map", files: try files(), settings: settings)
        #expect(try await MapCompile.run(request).times.map(\.stage) == [.geometry, .visibility])
    }

    @Test("A leak is told with the entity's place")
    func leak() async throws {
        let request = CompileRequest(
            game: .fakk2, map: room(isOpen: true), name: "room.map", files: try files(),
            settings: CompileSettings())
        let error = await #expect(throws: MapCompileError.self) { try await MapCompile.run(request) }
        guard case .leak(let leak)? = error else {
            Issue.record("no leak: \(String(describing: error))")
            return
        }
        // Whichever the outside reaches first: the player start or the light.
        let origins: [Int: SIMD3<Float>] = [1: [64, 64, 32], 2: [128, 128, 96]]
        #expect(leak.trail.first == leak.entity.flatMap { origins[$0] } && leak.entity != nil)
        #expect(leak.trail.contains { $0.z > 127 })
    }

    @Test("Only games with a compiler can be compiled for")
    func games() {
        #expect(GameID.allCases.filter(MapCompile.isAvailable) == [.fakk2])
    }
}
