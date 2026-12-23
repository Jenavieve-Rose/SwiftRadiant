// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's collision trace digests (tests/CollisionTests.cpp, golden/collision-traces.txt)
import RadiantBSP
import RadiantFoundation

@testable import RadiantCollision

/// The seeded random numbers the reference's trace digests are made from (xorshift32).
struct TraceRandom {
    /// The generator's state, never 0.
    var state: UInt32

    /// Starts the generator from a seed, 0 being taken as 1.
    ///
    /// - Parameter seed: The seed.
    init(seed: UInt32) { state = seed == 0 ? 1 : seed }

    /// Returns the next 32 random bits.
    ///
    /// - Returns: The bits.
    mutating func next() -> UInt32 {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        return state
    }

    /// Returns a random number from 0 up to but not including 1, from the top 24 bits.
    ///
    /// - Returns: The number.
    mutating func unit() -> Float { Float(next() >> 8) * (1 / 16_777_216 as Float) }

    /// Returns a random number between two others.
    ///
    /// - Parameters:
    ///   - low: The least.
    ///   - high: The greatest.
    /// - Returns: `low + (high - low) * unit()`.
    mutating func range(_ low: Float, _ high: Float) -> Float { low + (high - low) * unit() }
}

/// The reference's trace digests: 1,000 seeded traces through a map's world, folded with FNV-1a.
enum TraceGolden {
    /// The boxes the traces cycle through: a point, a cube, a player and a lopsided box.
    static let boxes: [(Vector3, Vector3)] = [
        (Vector3(0, 0, 0), Vector3(0, 0, 0)), (Vector3(-8, -8, -8), Vector3(8, 8, 8)),
        (Vector3(-16, -16, 0), Vector3(16, 16, 72)), (Vector3(-4, -12, -24), Vector3(20, 12, 8)),
    ]

    /// How many traces each map gets.
    static let traceCount = 1000

    /// Returns the 32-bit FNV-1a hash of a map's name, the generator's seed.
    ///
    /// - Parameter name: The map's name without `.bsp`.
    /// - Returns: The hash.
    static func seed(_ name: String) -> UInt32 {
        name.utf8.reduce(2_166_136_261 as UInt32) { hash, byte in (hash ^ UInt32(byte)) &* 16_777_619 }
    }

    /// Returns the traces of one map, made from its name and its world's bounds.
    ///
    /// - Parameters:
    ///   - name: The map's name, which seeds the generator.
    ///   - world: The world model's bounds as the map file stores them.
    /// - Returns: The requests, a tenth of them straight down and a fiftieth not moving.
    static func requests(name: String, world: BSPModel) -> [TraceRequest] {
        var random = TraceRandom(seed: seed(name))
        return (0..<traceCount).map { index in
            var start = Vector3.zero
            var end = Vector3.zero
            for axis in 0..<3 {
                start[axis] = random.range(world.mins[axis], world.maxs[axis])
                end[axis] = random.range(world.mins[axis], world.maxs[axis])
            }
            if index % 5 == 4 { end = Vector3(start.x, start.y, start.z - 2048) }
            if index % 50 == 49 { end = start }
            let (mins, maxs) = boxes[index % 4]
            return TraceRequest(from: start, to: end, mins: mins, maxs: maxs, mask: [.solid, .playerClip])
        }
    }

    /// Returns a map's digest line, as the reference prints it.
    ///
    /// - Parameters:
    ///   - name: The map's name.
    ///   - traces: The results of ``requests(name:world:)``.
    /// - Returns: `name digest hits=… startsolid=…`.
    static func line(name: String, traces: [Trace]) -> String {
        var digest = Digest()
        for trace in traces {
            digest.add(Int32(trace.allSolid ? 1 : 0))
            digest.add(Int32(trace.startSolid ? 1 : 0))
            digest.add(trace.contents.rawValue)
            digest.add(trace.surfaceFlags.rawValue)
            digest.add(trace.fraction.bitPattern)
            for axis in 0..<3 { digest.add(trace.endPosition[axis].bitPattern) }
            if trace.fraction < 1, !trace.allSolid {
                for axis in 0..<3 { digest.add(trace.plane.normal[axis].bitPattern) }
            }
        }
        let hits = traces.count { $0.fraction < 1 }
        let starts = traces.count { $0.startSolid }
        let hex = String(digest.hash, radix: 16)
        return "\(name) \(String(repeating: "0", count: 16 - hex.count))\(hex) hits=\(hits) startsolid=\(starts)"
    }

    /// A 64-bit FNV-1a hash over little-endian words.
    struct Digest {
        /// The hash so far.
        var hash: UInt64 = 1_469_598_103_934_665_603

        /// Adds a signed word's four bytes.
        ///
        /// - Parameter value: The word.
        mutating func add(_ value: Int32) { add(UInt32(bitPattern: value)) }

        /// Adds a word's four bytes, least significant first.
        ///
        /// - Parameter value: The word.
        mutating func add(_ value: UInt32) {
            for shift in stride(from: 0, to: 32, by: 8) {
                hash = (hash ^ UInt64((value >> UInt32(shift)) & 0xFF)) &* 1_099_511_628_211
            }
        }
    }
}
