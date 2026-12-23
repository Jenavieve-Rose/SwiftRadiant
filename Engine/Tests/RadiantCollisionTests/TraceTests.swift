// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantCollision

/// Checks the traces against the reference's digests on Ritual's example maps (T4.1), and by hand on the
/// letterbox map.
@Suite("Traces")
struct TraceTests {
    @Test(
        "T4.1: traces on Ritual's 32 example maps match the reference's golden digests", .tags(.parity),
        ExampleMaps.enabled)
    func exampleMapsMatchGoldenDigests() throws {
        let expected = try VisibilityAreaTests.fixtureLines("collision-traces.txt").filter { !$0.hasPrefix("#") }
        var lines: [String] = []
        for name in ExampleMaps.names {
            let map = try Self.exampleMap(name)
            let clip = try ClipMap(map: map)
            let traces = try clip.traces(TraceGolden.requests(name: name, world: map.models[0]), isParallel: false)
            lines.append(TraceGolden.line(name: name, traces: traces))
        }
        #expect(lines.count == 32)
        let differences = zip(lines, expected).filter { $0 != $1 }.map { "\($0) ≠ \($1)" }
        #expect(lines.count == expected.count)
        #expect(differences.isEmpty, "\(differences.joined(separator: "\n"))")
    }

    @Test(
        "A point trace down and up in the letterbox stops a clip epsilon off the floor and ceiling", ExampleMaps.enabled
    )
    func pointTraceStopsAtFloorAndCeiling() throws {
        let clip = try ClipMap(map: try Self.exampleMap("letterbox"))
        var context = TraceContext(map: clip)
        let down = try clip.trace(from: Vector3(0, 0, 128), to: Vector3(0, 0, -100), mask: .solid, context: &context)
        #expect(abs(down.endPosition.z - 0.125) < 1e-4)
        #expect(abs(down.plane.normal.z - 1) < 1e-4)
        #expect(down.contents.contains(.solid))
        let up = try clip.trace(from: Vector3(0, 0, 128), to: Vector3(0, 0, 400), mask: .solid, context: &context)
        #expect(abs(up.endPosition.z - 255.875) < 1e-4)
        #expect(abs(up.plane.normal.z + 1) < 1e-4)
    }

    @Test("A player's box in the letterbox lands on the floor and stops at the wall", ExampleMaps.enabled)
    func playerBoxStopsAtFloorAndWall() throws {
        let clip = try ClipMap(map: try Self.exampleMap("letterbox"))
        var context = TraceContext(map: clip)
        let mins = Vector3(-16, -16, 0)
        let maxs = Vector3(16, 16, 72)
        let fall = try clip.trace(
            from: Vector3(0, 0, 100), to: Vector3(0, 0, -100), mins: mins, maxs: maxs, mask: .solid,
            context: &context)
        #expect(abs(fall.endPosition.z - 0.125) < 1e-4)
        let walk = try clip.trace(
            from: Vector3(0, 0, 128), to: Vector3(400, 0, 128), mins: mins, maxs: maxs, mask: .solid,
            context: &context)
        #expect(abs(walk.endPosition.x - 239.875) < 1e-3)
        #expect(abs(walk.plane.normal.x + 1) < 1e-4)
        #expect(clip.modelCount >= 1)
    }

    @Test("A sight trace in the letterbox is clear inside and blocked by the floor", ExampleMaps.enabled)
    func sightTraceInLetterbox() throws {
        let clip = try ClipMap(map: try Self.exampleMap("letterbox"))
        var context = TraceContext(map: clip)
        #expect(
            try clip.sightTrace(from: Vector3(0, 0, 128), to: Vector3(100, 50, 64), mask: .solid, context: &context))
        #expect(
            !(try clip.sightTrace(from: Vector3(0, 0, 128), to: Vector3(0, 0, -100), mask: .solid, context: &context)))
        #expect(!(try clip.sightTrace(from: Vector3(0, 0, -4), to: Vector3(0, 0, -4), mask: .solid, context: &context)))
    }

    /// Reads one of Ritual's example maps.
    ///
    /// - Parameter name: The map's name without `.bsp`.
    /// - Returns: The map.
    /// - Throws: An error when the folder is missing or the map can't be read.
    static func exampleMap(_ name: String) throws -> BSPMap {
        let directory = try #require(ExampleMaps.directory)
        let bytes = try Data(contentsOf: directory.appending(path: "\(name).bsp"))
        return try BSPMap(bytes: [UInt8](bytes), name: "maps/example/\(name).bsp")
    }
}
