// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the switches of main, id's q3map/bsp.c, and the -fast, -nopassage and thread switches of VisMain,
// id's q3map/vis.c, and the -extra and -notrace switches of LightMain, id's q3map/light.c

import Foundation

/// How the compiler works out which clusters see which.
public enum VisMode: Equatable, Sendable {
    /// Passages, then the full flow clipped by them (q3map's `-vis`).
    case full

    /// Only the first rough bound (`-vis -fast`).
    case fast

    /// No work: every cluster sees every cluster, so the map loads (`-novis`).
    case none
}

/// Which of Ritual's two compilers' full vis flows to follow.
public enum VisMethod: Equatable, Sendable {
    /// newq3map's: passages first, then the full flow clipped by them, with id's separator cache (retail
    /// swamp1). ``MapCompileOptions/fixesKnownBugs`` turns the cache off, as it leaves some hidden portals
    /// visible.
    case passages

    /// The older q3map.exe's: the full flow without passages and without the separator cache (retail
    /// homes2evil).
    case portals
}

/// The switches of a whole compile: the BSP stage's, the vis mode and the light switches.
///
/// ```swift
/// var options = MapCompileOptions()
/// options.vis = .fast
/// options.lights = false
/// ```
public struct MapCompileOptions: Equatable, Sendable {
    /// The BSP stage's switches (`-nodetail`, `-nowater`, `-fulldetail` and the rest).
    public var geometry = GeometryOptions()

    /// How visibility is worked out.
    public var vis = VisMode.full

    /// Whether the light stage runs; without it the lightmaps stay as the BSP stage wrote them (`-nolight`
    /// turns it off).
    public var lights = true

    /// Whether each lightmap texel averages four samples (`-extra`); on by default, as the owner chose.
    public var extraSampling = true

    /// How far behind a portal's flow the results it reads may lag (`-window`): 32 runs in parallel and
    /// deterministically; 1 is Ritual's compilers on one thread (portal order included), byte for byte but
    /// serial.
    ///
    /// The owner first chose 64, then 32: at 64 one cluster of homes2evil sees 263 clusters where retail's sees
    /// 188, outside TC.3's ±20%, and at 32 every row of both oracles is within it.
    public var visWindow = 32

    /// How the full vis flow runs: Ritual's newer method, with passages (the default), or its older one.
    public var visMethod = VisMethod.passages

    /// The far plane vis culls at (`-farplane n`), overriding the worldspawn's `farplane` and `farplane_cull`
    /// keys; `nil` reads the keys.
    public var farplane: Float?

    /// Whether vis ignores any far plane, from the key or ``farplane`` (`-nofarplane`).
    public var noFarplane = false

    /// Whether the known bugs of id's and Ritual's compilers are fixed (`-fixbugs`); off by default, which gives
    /// retail's output.
    ///
    /// Turns on ``GeometryOptions/fixesRitualBugs`` and ``LightOptions``' `fixAlphaShadowWithoutImage`,
    /// `exactFormFactorPi`, `keepSolidHitPoint` and `limitsNearLights`, and turns off vis's separator cache. The
    /// files differ a little from Ritual's.
    public var fixesKnownBugs = false

    /// The most pieces of work run at once in every stage.
    ///
    /// 1 runs everything on one core. The BSP file is the same for any value.
    public var concurrency = ProcessInfo.processInfo.activeProcessorCount

    /// Creates the default options.
    public init() {}
}
