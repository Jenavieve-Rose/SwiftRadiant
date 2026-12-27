// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantMap
import RadiantTestSupport
import Synchronization
import Testing

@testable import RadiantTech3Compiler

/// T6.5 and T6.6 on one of the game's own maps, which takes most of a minute to compile.
@Suite("Stopping a big compile", .tags(.retailData), MapSources.enabled, .serialized)
struct StoppedCompileTests {
    /// A stage, how far to let it run, and the quickest way there.
    struct Place: CustomTestStringConvertible {
        /// The stage.
        let stage: String

        /// The share of it to let pass.
        let fraction: Double

        /// How visibility is worked out on the way.
        let vis: VisMode

        var testDescription: String { "\(stage) at \(fraction)" }
    }

    /// Stops in each stage: in visibility both early, among the passages, and in the long flows.
    static let places = [
        Place(stage: "geometry", fraction: 0.1, vis: .none), Place(stage: "geometry", fraction: 0.6, vis: .none),
        Place(stage: "vis", fraction: 0.03, vis: .full), Place(stage: "vis", fraction: 0.2, vis: .full),
        Place(stage: "light", fraction: 0.2, vis: .none), Place(stage: "light", fraction: 0.85, vis: .none),
    ]

    @Test("The compile ends within a second", arguments: places)
    func stop(at place: Place) async throws {
        let bytes = try #require(MapSources.bytes(at: "swamp1/swamp1.bak"))
        let shaders = try #require(try GeometryTestData.shaders())
        let document = try MapSource(bytes: bytes, file: "swamp1.map")
        var options = MapCompileOptions()
        options.vis = place.vis
        let stopper = Mutex<WorkMonitor?>(nil)
        let stopped = Mutex<ContinuousClock.Instant?>(nil)
        let last = Mutex(0.0)
        let monitor = WorkMonitor { report in
            last.withLock {
                #expect(report.fraction >= $0 || report.fraction == 0)
                $0 = report.fraction
            }
            guard report.stage == place.stage, report.fraction >= place.fraction else { return }
            stopped.withLock { if $0 == nil { $0 = .now } }
            stopper.withLock { $0?.stop() }
        }
        stopper.withLock { $0 = monitor }
        await #expect(throws: MapCompileError.stopped) {
            try await MapCompiler.compile(
                document: document, shaders: shaders, options: options, file: "swamp1.map", monitor: monitor)
        }
        let time = try #require(stopped.withLock { $0 }).duration(to: .now)
        print("stopped in \(place) after \(time)")
        #expect(time < .seconds(1))
    }
}
