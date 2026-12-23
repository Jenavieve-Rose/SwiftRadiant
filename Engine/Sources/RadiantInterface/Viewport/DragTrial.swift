// SPDX-License-Identifier: GPL-2.0-or-later
import QuartzCore
import RadiantEditor
import RadiantGeometry
import RadiantMap

/// A drag of many brushes in a circle, for measuring how soon the views show it.
@MainActor
final class DragTrial {
    /// How long the drag takes, in seconds.
    private static let duration = 8.0

    /// The number of brushes.
    let count: Int

    /// When the drag began, or 0 before it.
    private var start = 0.0

    /// The versions of the map that aren't shown yet, and when each was asked for.
    private var waiting: [(version: Int, time: Double)] = []

    /// How long the main thread worked on each step, in seconds.
    private var work: [Double] = []

    /// How long each step took until the scene had it, in seconds.
    private var delays: [Double] = []

    /// Takes the result.
    private let done: (String) -> Void

    /// Selects the brushes and gets ready.
    ///
    /// - Parameters:
    ///   - count: The number of brushes: the first of the map.
    ///   - scene: The map.
    ///   - done: Takes the result.
    init(count: Int, in scene: MapScene, done: @escaping (String) -> Void) {
        let brushes = scene.session.document.world?.brushes.prefix(count).map(\.id) ?? []
        self.count = brushes.count
        self.done = done
        scene.session.selection = Set(brushes)
        scene.onShown = { [weak self] in self?.note($0) }
    }

    /// Goes on with the drag.
    ///
    /// - Parameters:
    ///   - scene: The map.
    ///   - time: The time of the frame.
    /// - Returns: `true` while it is under way.
    func step(in scene: MapScene, at time: Double) -> Bool {
        if start == 0 {
            start = time
            scene.resetTimes()
            scene.tools.beginMove(at: .flat(.top, .zero), grabbed: .zero, grid: 1)
        }
        let angle = (time - start) * 2
        guard time - start < Self.duration else {
            scene.tools.cancel()
            scene.onShown = { _ in }
            done(report)
            start = .infinity
            return false
        }
        guard start < .infinity else { return false }
        // The pointer waits for the scene in the same way.
        guard scene.isReadyForStep else { return true }
        let (old, begin) = (scene.session.version, CACurrentMediaTime())
        scene.tools.drag(to: .flat(.top, [sin(angle) * 256, 256 - cos(angle) * 256]))
        work.append(CACurrentMediaTime() - begin)
        if scene.session.version != old { waiting.append((scene.session.version, begin)) }
        return true
    }

    /// Notes that the scene has a version of the map.
    ///
    /// - Parameter version: The version.
    private func note(_ version: Int) {
        let now = CACurrentMediaTime()
        // A version that was passed over for a newer one is shown by that one.
        delays += waiting.filter { $0.version <= version }.map { now - $0.time }
        waiting.removeAll { $0.version <= version }
    }

    /// What the drag says.
    private var report: String {
        func text(_ times: [Double]) -> String {
            let sorted = times.sorted()
            guard let last = sorted.last else { return "none" }
            return [sorted[sorted.count / 2], sorted[sorted.count * 99 / 100], last]
                .map { ($0 * 1000).formatted(.number.precision(.fractionLength(2))) }.joined(separator: " / ")
        }
        let late = delays.count { $0 > 1.0 / 120 }
        return """
            \(count) brushes, \(work.count) steps; tool \(text(work)) ms, until the scene has it \(text(delays)) ms \
            (usual / 99 in 100 / most), \(late) of \(delays.count) over 8.3 ms
            """
    }
}
