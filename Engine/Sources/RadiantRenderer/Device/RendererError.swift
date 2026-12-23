// SPDX-License-Identifier: GPL-2.0-or-later
import Synchronization

/// Why the renderer can't draw.
public struct RendererError: Error, Equatable, CustomStringConvertible {
    /// What went wrong, for the person at the Mac.
    public let description: String

    /// Creates an error.
    ///
    /// - Parameter description: What went wrong.
    init(_ description: String) { self.description = description }
}

/// Collects what the GPU says about finished frames, from whichever thread it says it on.
final class FrameLog: Sendable {
    /// What is known so far.
    private struct Entries {
        /// The first error since the last look.
        var error: String?

        /// The times of the latest frames.
        var times = FrameTimes()
    }

    /// The entries.
    private let entries = Mutex(Entries())

    /// The times of the latest frames.
    var times: FrameTimes { entries.withLock(\.times) }

    /// Notes an error.
    ///
    /// - Parameter error: What the GPU said.
    func record(error: String) {
        entries.withLock { $0.error = $0.error ?? error }
    }

    /// Changes the times.
    ///
    /// - Parameter change: The change.
    func record(_ change: @Sendable (inout FrameTimes) -> Void) {
        entries.withLock { change(&$0.times) }
    }

    /// Throws the first error the GPU reported since the last call.
    ///
    /// - Throws: ``RendererError`` with the GPU's words.
    func check() throws(RendererError) {
        let error = entries.withLock { entries in
            defer { entries.error = nil }
            return entries.error
        }
        if let error { throw RendererError(error) }
    }
}

/// How long frames took, for measuring against the screen's refresh rate.
public struct FrameTimes: Equatable, Sendable {
    /// The number of frames shown.
    public internal(set) var shownCount = 0

    /// When each frame appeared on the screen, in seconds.
    public internal(set) var shown: [Double] = []

    /// How long the GPU worked on each frame, in seconds.
    public internal(set) var gpu: [Double] = []

    /// How long the main thread worked on each frame, in seconds, without waiting for a drawable.
    public internal(set) var cpu: [Double] = []

    /// How often a frame had to wait until the GPU finished an older one.
    public internal(set) var waits = 0

    /// Creates empty times.
    public init() {}
}
