// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the timings main prints after each stage, id's q3map/bsp.c

public import RadiantMap

/// How long one stage of a compile took.
public struct StageTiming: Equatable, Sendable {
    /// The stage's name: `geometry`, `vis` or `light`.
    public var stage: String

    /// The time the stage took.
    public var duration: Duration

    /// Creates a timing.
    ///
    /// - Parameters:
    ///   - stage: The stage's name.
    ///   - duration: The time the stage took.
    public init(stage: String, duration: Duration) {
        self.stage = stage
        self.duration = duration
    }
}

/// What a compile made.
public struct MapCompileResult: Equatable, Sendable {
    /// The finished map: geometry, visibility, and light unless it was turned off.
    public var bsp: BSPFile

    /// The time each stage that ran took, in the order they ran.
    public var timings: [StageTiming]

    /// The number of clusters visibility was worked out for.
    public var clusterCount: Int

    /// The number of lightmap pages.
    public var lightmapPages: Int

    /// The number of patches whose lightmap the light stage left dark for a size mismatch.
    public var mismatchedPatches: Int

    /// The outlines of the portals between the clusters.
    public var portals: [[SIMD3<Float>]] = []

    /// What there is to say about the map.
    public var messages: [CompileMessage] = []

    /// The entities as they are written into the BSP file, in its order.
    public var entities: [CompiledEntity] = []

    /// The time of a stage, or nil when it did not run.
    ///
    /// - Parameter stage: The stage's name.
    /// - Returns: The time.
    public func duration(of stage: String) -> Duration? {
        timings.first { $0.stage == stage }?.duration
    }
}
