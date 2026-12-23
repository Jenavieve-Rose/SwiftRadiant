// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantTech3Compiler

/// The vis stage on hand-built portal files whose visibility is known (`CalcVis`).
@Suite("Visibility compiler")
struct VisibilityCompilerTests {
    /// Returns a portal across the plane `x = constant`, spanning a range of `y` and the height 0–64, wound so
    /// that it leads from `from` to `to` in the direction of increasing `x`.
    ///
    /// - Parameters:
    ///   - x: The plane.
    ///   - y: The range of `y`.
    ///   - from: The cluster at lower `x`.
    ///   - to: The cluster at higher `x`.
    ///   - isHint: Whether a hint made it.
    /// - Returns: The portal.
    static func wall(
        x: Float, y: ClosedRange<Float>, from: Int, to: Int, isHint: Bool = false
    ) -> PortalFile.Portal {
        let points = [
            SIMD3(x, y.lowerBound, 0), SIMD3(x, y.lowerBound, 64), SIMD3(x, y.upperBound, 64),
            SIMD3(x, y.upperBound, 0),
        ]
        return oriented(points, direction: SIMD3(1, 0, 0), from: from, to: to, isHint: isHint)
    }

    /// Returns a portal across the plane `y = constant`, spanning a range of `x` and the height 0–64, leading
    /// from `from` to `to` in the direction of increasing `y`.
    ///
    /// - Parameters:
    ///   - y: The plane.
    ///   - x: The range of `x`.
    ///   - from: The cluster at lower `y`.
    ///   - to: The cluster at higher `y`.
    /// - Returns: The portal.
    static func floorWall(y: Float, x: ClosedRange<Float>, from: Int, to: Int) -> PortalFile.Portal {
        let points = [
            SIMD3(x.lowerBound, y, 0), SIMD3(x.lowerBound, y, 64), SIMD3(x.upperBound, y, 64),
            SIMD3(x.upperBound, y, 0),
        ]
        return oriented(points, direction: SIMD3(0, 1, 0), from: from, to: to, isHint: false)
    }

    /// Winds points so that the portal's forward side faces a direction, as the BSP stage's portal file does.
    ///
    /// - Parameters:
    ///   - points: The corners.
    ///   - direction: The way from the first cluster to the second.
    ///   - from: The first cluster.
    ///   - to: The second cluster.
    ///   - isHint: Whether a hint made it.
    /// - Returns: The portal.
    static func oriented(
        _ points: [SIMD3<Float>], direction: SIMD3<Float>, from: Int, to: Int, isHint: Bool
    ) -> PortalFile.Portal {
        // The forward portal's plane is the winding's plane negated, and must point into the second cluster.
        let facesBack = VisMath.dot(VisWinding(points).plane.normal, direction) < 0
        return PortalFile.Portal(
            points: facesBack ? points : points.reversed(), frontCluster: from, backCluster: to, isHint: isHint)
    }

    /// Returns which clusters each cluster sees, as sets.
    ///
    /// - Parameter visibility: The visibility.
    /// - Returns: One set for each cluster.
    static func sets(_ visibility: ClusterVisibility) -> [Set<Int>] {
        (0..<visibility.clusterCount).map { cluster in
            Set((0..<visibility.clusterCount).filter { visibility.isVisible(from: cluster, to: $0) })
        }
    }

    /// Four rooms in a row along `x`, each 64 wide, joined by full-width openings.
    static let corridor = PortalFile(
        clusterCount: 4,
        portals: (1...3).map { wall(x: Float($0) * 64, y: 0...64, from: $0 - 1, to: $0) })

    /// Four rooms in a row whose openings zigzag.
    ///
    /// The openings span 0–16, then 48–64, then 0–16 across `y`. No line passes all
    /// three openings, so the first and last rooms can't see each other.
    static let zigzag = PortalFile(
        clusterCount: 4,
        portals: [
            wall(x: 64, y: 0...16, from: 0, to: 1), wall(x: 128, y: 48...64, from: 1, to: 2),
            wall(x: 192, y: 0...16, from: 2, to: 3),
        ])

    /// Four rooms in a U.
    ///
    /// Room 0 opens east into room 1, which opens north into room 2, which opens west into
    /// room 3, beside room 0 behind a wall. Room 3's opening lies in the plane of room 0's, so room 0 can't see
    /// round the corner into it.
    static let corner = PortalFile(
        clusterCount: 4,
        portals: [
            wall(x: 64, y: 0...64, from: 0, to: 1), floorWall(y: 64, x: 64...128, from: 1, to: 2),
            wall(x: 64, y: 64...128, from: 3, to: 2),
        ])

    @Test("Rooms in a straight line all see each other, in every flow")
    func corridorSeesAll() async throws {
        for flow in [VisibilityCompiler.Options.Flow.passagePortal, .portal, .passage, .fast] {
            let visibility = try await VisibilityCompiler.compile(Self.corridor, options: .init(flow: flow))
            #expect(Self.sets(visibility) == Array(repeating: Set(0..<4), count: 4))
        }
    }

    @Test("The lump is the cluster count, the row size, then rows padded to 64 bits")
    func lump() async throws {
        let visibility = try await VisibilityCompiler.compile(Self.corridor)
        #expect(visibility.clusterBytes == 8)
        let row: [UInt8] = [0x0F, 0, 0, 0, 0, 0, 0, 0]
        #expect(visibility.lumpBytes == [4, 0, 0, 0, 8, 0, 0, 0] + Array([[UInt8]](repeating: row, count: 4).joined()))
    }

    @Test("Rooms whose openings zigzag can't see from end to end; fast vis can")
    func zigzagCulls() async throws {
        let expected: [Set<Int>] = [[0, 1, 2], [0, 1, 2, 3], [0, 1, 2, 3], [1, 2, 3]]
        for flow in [VisibilityCompiler.Options.Flow.passagePortal, .portal, .passage] {
            let visibility = try await VisibilityCompiler.compile(Self.zigzag, options: .init(flow: flow))
            #expect(Self.sets(visibility) == expected, "\(flow)")
        }
        let fast = try await VisibilityCompiler.compile(Self.zigzag, options: .init(flow: .fast))
        #expect(Self.sets(fast) == Array(repeating: Set(0..<4), count: 4))
    }

    @Test("A room can't see round a corner into the room beside it")
    func cornerCulls() async throws {
        let visibility = try await VisibilityCompiler.compile(Self.corner)
        #expect(Self.sets(visibility) == [[0, 1, 2], [0, 1, 2, 3], [0, 1, 2, 3], [1, 2, 3]])
    }

    @Test("Hint portals read and flow as ordinary portals; only leaf merging would treat them apart")
    func hints() async throws {
        var hinted = Self.zigzag
        hinted.portals[1].isHint = true
        let again = try PortalFile(bytes: Array(hinted.text.utf8), file: "hint.prt")
        #expect(again.portals.map(\.isHint) == [false, true, false])
        let plain = try await VisibilityCompiler.compile(Self.zigzag)
        #expect(try await VisibilityCompiler.compile(again) == plain)
    }
}
