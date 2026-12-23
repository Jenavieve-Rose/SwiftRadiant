// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: RecursiveLeafFlow, RecursivePassagePortalFlow and ClipToSeperators with and without SEPERATORCACHE,
// id's q3map/visflow.c
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantTech3Compiler

/// id's separator cache (`SEPERATORCACHE`), on in newq3map and off in Ritual's older q3map.exe.
///
/// `ClipToSeperators` stores each separator it finds and returns as soon as the target is gone, so the cache
/// can hold only some of the separators; the next portal of the same cluster is then clipped by those alone
/// and can stay visible when the full set hides it. The expected counts come from id's C code run on the same
/// portals with the cache on and off; without the cache, sinkobject's lump is the one q3map.exe writes.
@Suite("Vis separator cache")
struct SeparatorCacheTests {
    /// Which flows and cache settings the tests run.
    static let flows: [(VisibilityCompiler.Options.Flow, Bool)] = [
        (.portal, true), (.portal, false), (.passagePortal, true), (.passagePortal, false),
    ]

    /// Counts the visible cluster pairs.
    ///
    /// - Parameter visibility: The visibility.
    /// - Returns: The set bits of every row.
    static func pairs(_ visibility: ClusterVisibility) -> Int {
        visibility.rows.reduce(0) { $0 + $1.nonzeroBitCount }
    }

    /// Runs one flow on a shipped example map's portal file, on one task.
    ///
    /// - Parameters:
    ///   - name: The example map.
    ///   - flow: The flow.
    ///   - caches: Whether the flow caches separators.
    /// - Returns: The visibility.
    /// - Throws: When the file is missing or rejected.
    static func example(
        _ name: String, flow: VisibilityCompiler.Options.Flow, caches: Bool
    ) async throws -> ClusterVisibility {
        let bytes = try #require(MapSources.bytes(at: "example/\(name).prt"))
        var options = VisibilityCompiler.Options(flow: flow, window: 1, concurrency: 1)
        options.cachesSeparators = caches
        return try await VisibilityCompiler.compile(try PortalFile(bytes: bytes, file: name), options: options)
    }

    @Test("Without the cache the flows give the same bytes on any number of tasks", arguments: [1, 64])
    func determinism(window: Int) async throws {
        let file = VisibilityDeterminismTests.grid(size: 7)
        for flow in [VisibilityCompiler.Options.Flow.portal, .passagePortal] {
            var options = VisibilityCompiler.Options(flow: flow, window: window, concurrency: 1)
            options.cachesSeparators = false
            let serial = try await VisibilityCompiler.compile(file, options: options)
            for tasks in [2, 5, 16] {
                options.concurrency = tasks
                let parallel = try await VisibilityCompiler.compile(file, options: options)
                #expect(parallel.lumpBytes == serial.lumpBytes, "\(flow), \(tasks) tasks")
            }
        }
    }

    @Test("On a grid of rooms, where no cluster's cache is cut short, the cache changes nothing")
    func gridUnchanged() async throws {
        let file = VisibilityDeterminismTests.grid(size: 10)
        for flow in [VisibilityCompiler.Options.Flow.portal, .passagePortal] {
            var options = VisibilityCompiler.Options(flow: flow, window: 1, concurrency: 1)
            let cached = try await VisibilityCompiler.compile(file, options: options)
            options.cachesSeparators = false
            let uncached = try await VisibilityCompiler.compile(file, options: options)
            #expect(cached.lumpBytes == uncached.lumpBytes, "\(flow)")
        }
    }

    /// The counts are id's C code's.
    ///
    /// They are the pairs the cached flow sees, those only the cut-short cache lets through, and those only the
    /// flow without it sees. That last is not quite empty, as without the cache each portal's separators
    /// come from the source already chopped for it (autocamera: one pair).
    @Test(
        "A cut-short cache leaves hidden clusters visible (id's bug)", MapSources.enabled,
        arguments: [
            ("sinkobject", VisibilityCompiler.Options.Flow.portal, 5_289, 10, 0),
            ("autocamera", .portal, 77_952, 1_210, 1),
            ("autocamera", .passagePortal, 77_030, 454, 1),
        ])
    func cutShort(
        name: String, flow: VisibilityCompiler.Options.Flow, cachedPairs: Int, onlyCached: Int, onlyUncached: Int
    ) async throws {
        let cached = try await Self.example(name, flow: flow, caches: true)
        let uncached = try await Self.example(name, flow: flow, caches: false)
        #expect(Self.pairs(cached) == cachedPairs)
        #expect(zip(cached.rows, uncached.rows).reduce(0) { $0 + ($1.0 & ~$1.1).nonzeroBitCount } == onlyCached)
        #expect(zip(uncached.rows, cached.rows).reduce(0) { $0 + ($1.0 & ~$1.1).nonzeroBitCount } == onlyUncached)
    }

    @Test("The compile's vis method picks the flow and the cache; -fixbugs drops the cache")
    func method() {
        var options = MapCompileOptions()
        var vis = MapCompiler.visOptions(options, farplane: 1800)
        #expect(vis.flow == .passagePortal && vis.cachesSeparators && vis.farplane == 1800)
        options.fixesKnownBugs = true
        vis = MapCompiler.visOptions(options, farplane: nil)
        #expect(vis.flow == .passagePortal && !vis.cachesSeparators && vis.farplane == nil)
        options.visMethod = .portals
        options.fixesKnownBugs = false
        vis = MapCompiler.visOptions(options, farplane: 3500)
        #expect(vis.flow == .portal && !vis.cachesSeparators)
        options.vis = .fast
        #expect(MapCompiler.visOptions(options, farplane: nil).flow == .fast)
    }
}
