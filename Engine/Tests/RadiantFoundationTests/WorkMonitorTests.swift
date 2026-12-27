// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Synchronization
import Testing

@Suite("Following and stopping long work")
struct WorkMonitorTests {
    /// Collects what a monitor reports.
    private final class Reports: Sendable {
        /// The reports so far.
        private let list = Mutex<[WorkProgress]>([])

        /// The reports so far.
        var all: [WorkProgress] { list.withLock { $0 } }

        /// Keeps a report.
        ///
        /// - Parameter progress: The report.
        func add(_ progress: WorkProgress) { list.withLock { $0.append(progress) } }
    }

    @Test("Parts fill their share of a stage, and a stage ends at 1")
    func parts() {
        let reports = Reports()
        let monitor = WorkMonitor { reports.add($0) }
        monitor.begin("vis")
        let first = monitor.part(0...0.25, of: 2)
        first.advance()
        first.advance()
        let second = monitor.part(0.25...1, of: 3)
        second.advance(by: 1)
        monitor.end()
        #expect(reports.all.map(\.stage) == Array(repeating: "vis", count: 5))
        #expect(reports.all.map(\.fraction) == [0, 0.125, 0.25, 0.5, 1])
    }

    @Test("Progress never goes back, whichever core reports first")
    func grows() {
        let reports = Reports()
        let monitor = WorkMonitor { reports.add($0) }
        monitor.begin("light")
        let part = monitor.part(0...1, of: 10_000)
        _ = ParallelStage.mapNow(Array(0..<10_000), isParallel: true) { _ in part.advance() }
        monitor.end()
        let fractions = reports.all.map(\.fraction)
        #expect(fractions == fractions.sorted())
        #expect(fractions.last == 1)
        // Small steps aren't worth a report each.
        #expect(fractions.count <= 402)
    }

    @Test("More work than announced stays inside the part, and a part without work is full at once")
    func limits() {
        let reports = Reports()
        let monitor = WorkMonitor { reports.add($0) }
        monitor.begin("geometry")
        monitor.part(0...0.5, of: 1).advance(by: 5)
        monitor.part(0.5...0.75, of: 0).advance()
        #expect(reports.all.map(\.fraction) == [0, 0.5, 0.75])
    }

    @Test("A monitor stays stopped")
    func stops() {
        let monitor = WorkMonitor()
        #expect(!monitor.isStopped)
        monitor.stop()
        monitor.begin("light")
        #expect(monitor.isStopped)
    }
}
