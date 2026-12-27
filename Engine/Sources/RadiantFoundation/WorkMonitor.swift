// SPDX-License-Identifier: GPL-2.0-or-later
import Synchronization

/// How far a stage of long work is.
public struct WorkProgress: Equatable, Sendable {
    /// The stage's name, such as `vis`.
    public let stage: String

    /// The share that is done, from 0 to 1.
    public let fraction: Double

    /// Creates a report.
    ///
    /// - Parameters:
    ///   - stage: The stage's name.
    ///   - fraction: The share that is done, from 0 to 1.
    public init(stage: String, fraction: Double) { (self.stage, self.fraction) = (stage, fraction) }
}

/// Follows long work, such as a compile, and stops it.
///
/// The work tells the monitor which stage begins and how much of it is done, from any core, and asks between
/// pieces whether it should stop. Neither changes what the work makes. Within a stage, progress never goes back.
///
/// ```swift
/// let monitor = WorkMonitor { print($0.stage, $0.fraction) }
/// monitor.begin("light")
/// let part = monitor.part(0...1, of: surfaces.count)
/// for surface in surfaces where !monitor.isStopped {
///     light(surface)
///     part.advance()
/// }
/// ```
public final class WorkMonitor: Sendable {
    /// The smallest step worth a report.
    private static let smallestStep = 0.0025

    /// What the monitor knows.
    private struct State {
        /// The stage at work.
        var stage = ""

        /// The share of it that was last reported.
        var fraction = 0.0
    }

    /// What the monitor knows.
    private let state = Mutex(State())

    /// Whether the work should stop.
    private let stopped = Atomic(false)

    /// Receives the reports.
    private let report: @Sendable (WorkProgress) -> Void

    /// Creates a monitor.
    ///
    /// - Parameter report: Receives the reports one at a time, from any thread. It must be quick, and must not
    ///   report progress itself.
    public init(report: @escaping @Sendable (WorkProgress) -> Void = { _ in }) { self.report = report }

    /// Whether the work should stop.
    public var isStopped: Bool { stopped.load(ordering: .relaxed) }

    /// Tells the work to stop as soon as it can.
    public func stop() { stopped.store(true, ordering: .relaxed) }

    /// Begins a stage at 0.
    ///
    /// - Parameter stage: The stage's name.
    public func begin(_ stage: String) {
        state.withLock {
            $0 = State(stage: stage)
            report(WorkProgress(stage: stage, fraction: 0))
        }
    }

    /// Ends the stage at 1.
    public func end() { reach(1, isLast: true) }

    /// Returns a counter for a part of the stage.
    ///
    /// - Parameters:
    ///   - range: The part's place in the stage, within 0 and 1.
    ///   - total: How much work the part has, in any unit.
    /// - Returns: The counter.
    public func part(_ range: ClosedRange<Double>, of total: Int) -> WorkPart {
        WorkPart(monitor: self, range: range, total: total)
    }

    /// Reports a share of the stage, if it is ahead of the last by enough.
    ///
    /// - Parameters:
    ///   - fraction: The share that is done.
    ///   - isLast: Whether a part ends there, which is reported however small the step.
    fileprivate func reach(_ fraction: Double, isLast: Bool) {
        state.withLock {
            guard fraction > $0.fraction, isLast || fraction - $0.fraction >= Self.smallestStep else { return }
            $0.fraction = fraction
            report(WorkProgress(stage: $0.stage, fraction: fraction))
        }
    }
}

/// Counts the work of one part of a stage, from any core.
public final class WorkPart: Sendable {
    /// The monitor that reports it.
    public let monitor: WorkMonitor

    /// The part's place in the stage.
    private let range: ClosedRange<Double>

    /// How much work the part has.
    private let total: Int

    /// How much of it is done.
    private let done = Atomic(0)

    /// Creates a counter.
    ///
    /// - Parameters:
    ///   - monitor: The monitor that reports it.
    ///   - range: The part's place in the stage.
    ///   - total: How much work the part has.
    fileprivate init(monitor: WorkMonitor, range: ClosedRange<Double>, total: Int) {
        (self.monitor, self.range, self.total) = (monitor, range, max(total, 1))
    }

    /// Adds finished work.
    ///
    /// - Parameter amount: How much, in the unit of the part's total.
    public func advance(by amount: Int = 1) {
        let done = min(done.wrappingAdd(amount, ordering: .relaxed).newValue, total)
        let share = Double(done) / Double(total)
        monitor.reach(
            range.lowerBound + (range.upperBound - range.lowerBound) * share, isLast: done == total)
    }
}
