// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantRenderer

/// What a measured flight says about the frames.
struct FrameReport: Equatable, CustomStringConvertible {
    /// The number of frames shown.
    let count: Int

    /// The frames shown each second.
    let rate: Double

    /// The number of the screen's refreshes that showed the frame before again.
    let missed: Int

    /// The number of refreshes for which the system asked for no frame, which are among those missed.
    let unasked: Int

    /// The number of frames the app itself began or finished too late for their refresh.
    ///
    /// A refresh missed beyond these was the system's, such as another window that covered this one.
    let late: Int

    /// The number of frames that never reached the screen, as when the window is covered.
    let unseen: Int

    /// The time the main thread took for a frame, in milliseconds: usually, for 99 in 100, and at most.
    let cpu: SIMD3<Double>

    /// The time the GPU took for a frame, likewise.
    let gpu: SIMD3<Double>

    /// How often a frame waited for the GPU.
    let waits: Int

    /// Works a report out.
    ///
    /// - Parameters:
    ///   - times: The frames' times.
    ///   - refresh: The time between two refreshes of the screen, in seconds.
    ///   - late: The number of frames the app was late with.
    ///   - unasked: The number of refreshes for which the system asked for no frame.
    init(_ times: FrameTimes, refresh: Double, late: Int, unasked: Int) {
        self.late = late
        self.unasked = unasked
        unseen = times.shown.count { $0 <= 0 }
        let shown = times.shown.filter { $0 > 0 }.sorted()
        count = shown.count
        let length = (shown.last ?? 0) - (shown.first ?? 0)
        rate = length > 0 ? Double(shown.count - 1) / length : 0
        missed = zip(shown, shown.dropFirst()).reduce(0) { sum, pair in
            sum + max(0, Int(((pair.1 - pair.0) / refresh).rounded()) - 1)
        }
        cpu = Self.summary(times.cpu)
        gpu = Self.summary(times.gpu)
        waits = times.waits
    }

    /// Returns the middle, the 99th percentile and the largest of some times.
    ///
    /// - Parameter times: The times in seconds.
    /// - Returns: The three in milliseconds.
    private static func summary(_ times: [Double]) -> SIMD3<Double> {
        let sorted = times.sorted()
        guard let last = sorted.last else { return .zero }
        return SIMD3(sorted[sorted.count / 2], sorted[sorted.count * 99 / 100], last) * 1000
    }

    var description: String {
        func text(_ times: SIMD3<Double>) -> String {
            (0..<3).map { times[$0].formatted(.number.precision(.fractionLength(2))) }.joined(separator: " / ")
        }
        let speed = rate.formatted(.number.precision(.fractionLength(2)))
        return """
            \(count) frames, \(speed) a second, \(missed) refreshes missed, \(unasked) not asked for, \(late) frames late, \
            \(unseen) unseen, \(waits) waits; \
            CPU \(text(cpu)) ms, GPU \(text(gpu)) ms (usual / 99 in 100 / most)
            """
    }
}
