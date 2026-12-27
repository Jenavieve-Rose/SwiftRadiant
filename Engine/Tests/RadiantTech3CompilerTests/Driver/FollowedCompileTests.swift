// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantMap
import Synchronization
import Testing

@testable import RadiantTech3Compiler

/// A compile as the app runs it: with progress, a way to stop it, and messages that name what they are about.
@Suite("Following and stopping a compile")
struct FollowedCompileTests {
    /// Compiles map text.
    ///
    /// - Parameters:
    ///   - text: The map.
    ///   - monitor: What follows the compile.
    /// - Returns: The result.
    /// - Throws: The compiler's error.
    private func compile(_ text: String, monitor: WorkMonitor = WorkMonitor()) async throws -> MapCompileResult {
        let document = try MapSource(bytes: Array(text.utf8), file: "test.map")
        return try await MapCompiler.compile(
            document: document, shaders: try GeometryTestData.plainShaders(), file: "test.map", monitor: monitor)
    }

    @Test("Every stage reports from 0 to 1, in order, and the bytes are the same as without a monitor")
    func progress() async throws {
        let reports = Mutex<[WorkProgress]>([])
        let followed = try await compile(
            MapCompilerTests.sealed, monitor: WorkMonitor { report in reports.withLock { $0.append(report) } })
        let plain = try await compile(MapCompilerTests.sealed)
        #expect(followed.bsp.bytes() == plain.bsp.bytes())
        let all = reports.withLock { $0 }
        for stage in ["geometry", "vis", "light"] {
            let fractions = all.filter { $0.stage == stage }.map(\.fraction)
            #expect(fractions == fractions.sorted())
            #expect(fractions.first == 0)
            #expect(fractions.last == 1)
        }
        #expect(all.map(\.stage) == all.map(\.stage).sorted { Self.place($0) < Self.place($1) })
    }

    /// A stage's place in the order they run in.
    ///
    /// - Parameter stage: The stage.
    /// - Returns: The place.
    private static func place(_ stage: String) -> Int { ["geometry", "vis", "light"].firstIndex(of: stage) ?? 3 }

    @Test("Stopping in a stage ends the compile there", arguments: ["geometry", "vis", "light"])
    func stop(in stage: String) async throws {
        let stages = Mutex<Set<String>>([])
        let stopper = Mutex<WorkMonitor?>(nil)
        let monitor = WorkMonitor { report in
            stages.withLock { _ = $0.insert(report.stage) }
            if report.stage == stage { stopper.withLock { $0?.stop() } }
        }
        stopper.withLock { $0 = monitor }
        await #expect(throws: MapCompileError.stopped) { try await compile(MapCompilerTests.sealed, monitor: monitor) }
        #expect(stages.withLock { $0.count } == Self.place(stage) + 1)
    }

    @Test("Cancelling the task stops the compile")
    func cancel() async throws {
        let task = Task { () -> MapCompileResult in
            // Begin only when the task is cancelled, so that the test doesn't depend on speed.
            while !Task.isCancelled { await Task.yield() }
            return try await compile(MapCompilerTests.sealed)
        }
        task.cancel()
        await #expect(throws: MapCompileError.stopped) { try await task.value }
    }

    @Test("A leak brings its trail, from the entity through the hole, and the entity's place in the file")
    func leak() async throws {
        let error = await #expect(throws: MapCompileError.self) { try await compile(MapCompilerTests.leaky) }
        guard case .leak(let leak) = error else {
            Issue.record("no leak: \(String(describing: error))")
            return
        }
        #expect(leak.trail.first == SIMD3(64, 64, 32))
        #expect(leak.entity == 1)
        // The +x wall is missing, so some step of the trail leaves the room there.
        #expect(
            zip(leak.trail, leak.trail.dropFirst()).contains { from, to in
                guard from.x <= 256, to.x >= 256, from.x < to.x else { return false }
                let hole = from + (to - from) * ((256 - from.x) / (to.x - from.x))
                return (0...256).contains(hole.y) && (0...128).contains(hole.z)
            })
    }

    @Test("A grouped brush before the leaking entity doesn't shift the entity's place")
    func leakAfterGroup() async throws {
        let group = TestMaps.entity(
            [("classname", "func_group")], TestMaps.box(SIMD3(32, 32, 0), SIMD3(48, 48, 16)))
        let world = TestMaps.entity(
            [("classname", "worldspawn")], TestMaps.room(SIMD3(0, 0, 0), SIMD3(256, 256, 128), gap: true))
        let start = TestMaps.entity([("classname", "info_player_start"), ("origin", "64 64 32")])
        let error = await #expect(throws: MapCompileError.self) { try await compile(world + group + start) }
        guard case .leak(let leak) = error else {
            Issue.record("no leak: \(String(describing: error))")
            return
        }
        #expect(leak.entity == 2)
    }

    @Test("A brush the compiler leaves out is named by its place in the file")
    func leftOutBrush() async throws {
        // Two walls that face each other on one plane: the brush has no inside.
        let flat = TestMaps.box(SIMD3(32, 32, 16), SIMD3(48, 48, 16))
        let text =
            TestMaps.entity(
                [("classname", "worldspawn")], TestMaps.room(SIMD3(0, 0, 0), SIMD3(256, 256, 128)) + flat)
            + TestMaps.entity([("classname", "info_player_start"), ("origin", "64 64 32")])
        let result = try await compile(text)
        #expect(result.messages.map(\.entity) == [0])
        #expect(result.messages.map(\.primitive) == [6])
        #expect(try await compile(MapCompilerTests.sealed).messages.isEmpty)
    }

    @Test("A sealed map brings the outlines of the portals between its clusters")
    func portals() async throws {
        // A wall with a doorway cuts the room into clusters.
        let wall = [
            TestMaps.box(SIMD3(120, 0, 0), SIMD3(136, 96, 128)), TestMaps.box(SIMD3(120, 160, 0), SIMD3(136, 256, 128)),
        ].joined()
        let text =
            TestMaps.entity(
                [("classname", "worldspawn")], TestMaps.room(SIMD3(0, 0, 0), SIMD3(256, 256, 128)) + wall)
            + TestMaps.entity([("classname", "info_player_start"), ("origin", "64 64 32")])
        let result = try await compile(text)
        #expect(!result.portals.isEmpty)
        #expect(result.portals.allSatisfy { $0.count >= 3 })
        let doorway = result.portals.contains { points in
            points.allSatisfy { (120...136).contains($0.x) && (96...160).contains($0.y) }
        }
        #expect(doorway)
    }
}
