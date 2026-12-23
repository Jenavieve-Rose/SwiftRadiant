// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantTech3Compiler

/// The far plane: no portal sees one whose sphere lies wholly beyond it (Ritual's `farplane`).
@Suite("Vis far plane")
struct FarplaneTests {
    /// Which clusters cluster 0 of the corridor sees with a far plane.
    ///
    /// - Parameters:
    ///   - farplane: The far plane, or `nil`.
    ///   - flow: The flow.
    /// - Returns: The clusters seen.
    /// - Throws: When the stage rejects the portals.
    func seen(farplane: Float?, flow: VisibilityCompiler.Options.Flow) async throws -> Set<Int> {
        let options = VisibilityCompiler.Options(flow: flow, concurrency: 1, farplane: farplane)
        let visibility = try await VisibilityCompiler.compile(VisibilityCompilerTests.corridor, options: options)
        return VisibilityCompilerTests.sets(visibility)[0]
    }

    /// The corridor's openings are 64 apart with radii of 45.25, so the first and last are 128 apart: beyond a
    /// far plane of 30 (128 > 30 + 90.5) but not of 40. id's commented-out form, which takes the radii off,
    /// would cull at 40 too; that form doesn't give Ritual's lumps.
    @Test("The radii are added to the far plane", arguments: [VisibilityCompiler.Options.Flow.fast, .passagePortal])
    func radiiAdded(flow: VisibilityCompiler.Options.Flow) async throws {
        #expect(try await seen(farplane: nil, flow: flow) == [0, 1, 2, 3])
        #expect(try await seen(farplane: 40, flow: flow) == [0, 1, 2, 3])
        #expect(try await seen(farplane: 30, flow: flow) == [0, 1, 2])
        #expect(try await seen(farplane: 0, flow: flow) == [0, 1, 2, 3])
    }

    @Test("A portal exactly at the far plane and both radii is not beyond it")
    func isBeyond() {
        var near = VisPortal(
            winding: VisWinding([SIMD3(0, 0, 0), SIMD3(0, 0, 2), SIMD3(0, 2, 2), SIMD3(0, 2, 0)]),
            plane: VisPlane(normal: SIMD3(1, 0, 0), dist: 0), leaf: 0)
        near.radius = 1
        var far = near
        far.origin.x += 102
        #expect(!VisPortalGraph.isBeyond(near, far, farplane: 100))
        far.origin.x += 0.01
        #expect(VisPortalGraph.isBeyond(near, far, farplane: 100))
    }
}
