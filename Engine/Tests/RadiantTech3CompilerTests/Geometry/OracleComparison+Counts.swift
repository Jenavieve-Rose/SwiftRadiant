// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the TC.2 checks of the map compiler plan, against Ritual's own BSP files

import RadiantBSP
import RadiantCollision
import RadiantFoundation

extension OracleComparison {
    /// The counts TC.2 holds equal: name, ours, Ritual's.
    ///
    /// Vertices and indexes are those the surfaces use: Ritual's files carry more of both than their surfaces
    /// name (`homes2evil.bsp` has 83139 indexes, its surfaces use 71109).
    var counts: [(name: String, ours: Int, oracle: Int)] {
        let kept = oracle.surfaces
        return [
            ("surfaces", ours.surfaces.count, kept.count),
            ("vertices", ours.surfaces.reduce(0) { $0 + $1.vertexCount }, kept.reduce(0) { $0 + $1.vertexCount }),
            ("indexes", ours.surfaces.reduce(0) { $0 + $1.indexCount }, kept.reduce(0) { $0 + $1.indexCount }),
            ("leafs", ours.leafs.count, oracle.leafs.count),
            ("nodes", ours.nodes.count, oracle.nodes.count),
            ("leaf surfaces", ours.leafSurfaces.count, oracle.leafSurfaces.count),
        ]
    }

    /// The leafs whose cluster, area, bounds or brush list differ from Ritual's, by number; the surface lists
    /// are checked by ``leafsWithOtherSurfaces``.
    var otherLeafs: [Int] {
        ours.leafs.indices.filter { index in
            guard index < oracle.leafs.count else { return true }
            let (mine, theirs) = (ours.leafs[index], oracle.leafs[index])
            return mine.cluster != theirs.cluster || mine.area != theirs.area || mine.mins != theirs.mins
                || mine.maxs != theirs.maxs || mine.firstLeafBrush != theirs.firstLeafBrush
                || mine.leafBrushCount != theirs.leafBrushCount
        } + Array(ours.leafs.count..<max(ours.leafs.count, oracle.leafs.count))
    }

    /// Sweeps seeded random boxes through both worlds and counts those that end alike.
    ///
    /// A trace agrees only when every field of the result is the same to the bit: fraction, end, plane, surface
    /// flags, contents and the solid flags. Starts and ends are spread over Ritual's world bounds; half the boxes
    /// are points, the rest up to 32 units.
    ///
    /// - Parameters:
    ///   - count: How many traces.
    ///   - seed: The generator's seed.
    /// - Returns: How many agree.
    /// - Throws: ``MalformedDataError`` when a map has no collision model, or the engine's error from a trace.
    func agreeingTraces(count: Int, seed: UInt64) throws -> Int {
        let mine = try ClipMap(map: ours)
        let theirs = try ClipMap(map: oracle)
        var (myContext, theirContext) = (TraceContext(map: mine), TraceContext(map: theirs))
        var random = SeededRandom(state: seed)
        let (low, high) = (oracle.models[0].mins, oracle.models[0].maxs)
        let mask = ContentFlags(rawValue: ~ContentFlags.origin.rawValue)
        var agreeing = 0
        for _ in 0..<count {
            let start = random.point(low, high)
            let end = random.point(low, high)
            let half = random.next() & 1 == 0 ? Vector3.zero : random.point(.one, Vector3(repeating: 32)) / 2
            let a = try mine.trace(from: start, to: end, mins: -half, maxs: half, mask: mask, context: &myContext)
            let b = try theirs.trace(
                from: start, to: end, mins: -half, maxs: half, mask: mask, context: &theirContext)
            if a == b { agreeing += 1 }
        }
        return agreeing
    }
}

/// A small seeded generator, so the traces are the same on every run (SplitMix64).
struct SeededRandom {
    /// The generator's state.
    var state: UInt64

    /// The next 64 random bits.
    ///
    /// - Returns: The bits.
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    /// A point in a box.
    ///
    /// - Parameters:
    ///   - low: The box's least corner.
    ///   - high: Its greatest.
    /// - Returns: The point.
    mutating func point(_ low: Vector3, _ high: Vector3) -> Vector3 {
        var result = Vector3.zero
        for axis in 0..<3 {
            let unit = Float(next() >> 40) / Float(1 << 24)
            result[axis] = low[axis] + unit * (high[axis] - low[axis])
        }
        return result
    }
}
