// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantBSP
import RadiantFoundation

/// TC.4's measure of how close relit colours are to retail's: per channel, the mean and 95th percentile of
/// the absolute difference over sampled points, in 1/255 units.
struct LightComparison: CustomStringConvertible {
    /// The number of points compared.
    var count: Int

    /// The mean absolute difference of each channel.
    var mean: SIMD3<Double>

    /// The 95th percentile of the absolute difference of each channel.
    var percentile95: SIMD3<Double>

    /// The match criteria: mean ≤ 8 and 95th percentile ≤ 24 in every channel.
    var passes: Bool { mean.max() <= 8 && percentile95.max() <= 24 }

    /// The numbers, for test output.
    var description: String {
        func format(_ value: SIMD3<Double>) -> String {
            "(\((0..<3).map { String(Double(Int(value[$0] * 100)) / 100) }.joined(separator: ", ")))"
        }
        return "n=\(count) mean=\(format(mean)) p95=\(format(percentile95))"
    }

    /// Compares colours at given positions of two byte arrays.
    ///
    /// - Parameters:
    ///   - ours: The relit bytes.
    ///   - theirs: Retail's bytes.
    ///   - offsets: The offset of each point's first channel; three channels follow.
    init(_ ours: [UInt8], _ theirs: [UInt8], offsets: [Int]) {
        count = offsets.count
        var differences: [[Double]] = [[], [], []]
        for offset in offsets {
            for channel in 0..<3 {
                differences[channel].append(abs(Double(ours[offset + channel]) - Double(theirs[offset + channel])))
            }
        }
        var mean = SIMD3<Double>.zero
        var percentile = SIMD3<Double>.zero
        for channel in 0..<3 where !differences[channel].isEmpty {
            let sorted = differences[channel].sorted()
            mean[channel] = sorted.reduce(0, +) / Double(sorted.count)
            percentile[channel] = sorted[min(sorted.count - 1, sorted.count * 95 / 100)]
        }
        self.mean = mean
        percentile95 = percentile
    }

    /// Picks up to a number of items evenly with a fixed pseudo-random sequence, the same every run.
    ///
    /// - Parameters:
    ///   - items: The items.
    ///   - count: The most to pick.
    /// - Returns: The items picked, in their order.
    static func sample<Item>(_ items: [Item], count: Int) -> [Item] {
        if items.count <= count { return items }
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        var picked = Set<Int>()
        while picked.count < count {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            picked.insert(Int((state >> 33) % UInt64(items.count)))
        }
        return picked.sorted().map { items[$0] }
    }

    /// Returns the byte offsets of every lightmap texel of a map's lightmapped surfaces.
    ///
    /// - Parameter map: The map.
    /// - Returns: The offsets into the lightmap lump.
    static func litTexelOffsets(_ map: BSPMap) -> [Int] {
        var offsets: [Int] = []
        for surface in map.surfaces where surface.lightmap >= 0 {
            for j in 0..<surface.lightmapHeight {
                for i in 0..<surface.lightmapWidth {
                    offsets.append(((surface.lightmap * 128 + surface.lightmapY + j) * 128 + surface.lightmapX + i) * 3)
                }
            }
        }
        return offsets
    }

    /// Returns the indexes of the draw vertices whose colours the light stage computes.
    ///
    /// - Parameter map: The map.
    /// - Returns: The vertex indexes.
    static func litVertices(_ map: BSPMap) -> [Int] {
        map.surfaces.filter { $0.lightmap != -1 || $0.kind == .triangleSoup }
            .flatMap { $0.firstVertex..<($0.firstVertex + $0.vertexCount) }
    }
}

/// How many items of two lumps differ, over the whole lump.
struct LightDifference: CustomStringConvertible {
    /// The number of items compared: texels, vertices or grid points.
    var count: Int

    /// The number of items with any byte different.
    var differing: Int

    /// The largest difference of one byte.
    var largest: Int

    /// Whether both lumps are the same size.
    var sameSize: Bool

    /// Whether the lumps are equal.
    var isExact: Bool { sameSize && count > 0 && differing == 0 }

    /// The numbers, for test output.
    var description: String { "\(differing) of \(count) differ (at most \(largest))" }

    /// Compares two lumps item by item.
    ///
    /// - Parameters:
    ///   - ours: Our bytes.
    ///   - theirs: Retail's bytes.
    ///   - itemSize: The bytes of one item.
    init(_ ours: [UInt8], _ theirs: [UInt8], itemSize: Int) {
        sameSize = ours.count == theirs.count
        count = theirs.count / itemSize
        differing = 0
        largest = 0
        for start in stride(from: 0, to: min(ours.count, theirs.count) / itemSize * itemSize, by: itemSize) {
            let worst = (start..<(start + itemSize)).map { abs(Int(ours[$0]) - Int(theirs[$0])) }.max() ?? 0
            if worst > 0 { differing += 1 }
            largest = max(largest, worst)
        }
    }
}
