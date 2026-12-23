// SPDX-License-Identifier: GPL-2.0-or-later
import Testing

@testable import RadiantTech3Compiler

/// The vis stage gives the same bytes however many tasks run it (TC.5, D18).
@Suite("Visibility determinism")
struct VisibilityDeterminismTests {
    /// A grid of rooms 64 units square, each opening into its east and north neighbours through a gap whose
    /// place and width vary from wall to wall, so the flow clips through many separators.
    ///
    /// - Parameter size: The rooms along each side.
    /// - Returns: The portal file.
    static func grid(size: Int) -> PortalFile {
        var portals: [PortalFile.Portal] = []
        func room(_ x: Int, _ y: Int) -> Int { y * size + x }
        func gap(_ seed: Int, base: Float) -> ClosedRange<Float> {
            let start = Float((seed * 37) % 40)
            let width = Float(8 + (seed * 11) % 24)
            return (base + start)...(base + start + width)
        }
        for y in 0..<size {
            for x in 0..<size {
                let seed = room(x, y)
                if x + 1 < size {
                    portals.append(
                        VisibilityCompilerTests.wall(
                            x: Float(x + 1) * 64, y: gap(seed, base: Float(y) * 64), from: room(x, y),
                            to: room(x + 1, y)))
                }
                if y + 1 < size {
                    portals.append(
                        VisibilityCompilerTests.floorWall(
                            y: Float(y + 1) * 64, x: gap(seed + 7, base: Float(x) * 64), from: room(x, y),
                            to: room(x, y + 1)))
                }
            }
        }
        return PortalFile(clusterCount: size * size, portals: portals)
    }

    @Test("Any number of tasks gives the bytes of one, in every flow and window", arguments: [1, 4, 32, 64])
    func concurrency(window: Int) async throws {
        let file = Self.grid(size: 7)
        for flow in [VisibilityCompiler.Options.Flow.passagePortal, .portal, .passage, .fast] {
            let serial = try await VisibilityCompiler.compile(
                file, options: .init(flow: flow, window: window, concurrency: 1))
            for tasks in [2, 5, 16] {
                let parallel = try await VisibilityCompiler.compile(
                    file, options: .init(flow: flow, window: window, concurrency: tasks))
                #expect(parallel.lumpBytes == serial.lumpBytes, "\(flow), \(tasks) tasks")
            }
        }
    }

    @Test("Every flow sees no more than fast vis, and the full flows see less", arguments: [1, 32, 64])
    func bounds(window: Int) async throws {
        let file = Self.grid(size: 7)
        let fast = try await VisibilityCompiler.compile(file, options: .init(flow: .fast))
        let fastCount = fast.rows.reduce(0) { $0 + $1.nonzeroBitCount }
        for flow in [VisibilityCompiler.Options.Flow.passagePortal, .portal, .passage] {
            let visibility = try await VisibilityCompiler.compile(
                file, options: .init(flow: flow, window: window))
            #expect(zip(visibility.rows, fast.rows).allSatisfy { $0 & ~$1 == 0 }, "\(flow)")
            let count = visibility.rows.reduce(0) { $0 + $1.nonzeroBitCount }
            if flow != .passage { #expect(count < fastCount, "\(flow)") }
        }
    }
}
