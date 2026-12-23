// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_Dump_f, CM_DumpFnv and CM_DumpFloods in Reference/patches/02-cmdump.patch
import RadiantBSP
import RadiantFoundation

@testable import RadiantCollision

/// Prints what the reference's `cmdump` command prints for a clip map (T4.2, T4.4).
struct ClipDump {
    /// The clip map, freshly loaded: every door shut, as `CM_LoadMap` leaves them.
    let map: ClipMap

    /// The map's path as the command was given it.
    let path: String

    /// The FNV-1a 64-bit offset basis.
    static let fnvBasis: UInt64 = 1_469_598_103_934_665_603

    /// Hashes bytes into an FNV-1a 64-bit digest (`CM_DumpFnv`).
    ///
    /// - Parameters:
    ///   - hash: The digest so far.
    ///   - bytes: The bytes.
    /// - Returns: The new digest.
    static func fnv(_ hash: UInt64, _ bytes: some Sequence<UInt8>) -> UInt64 {
        bytes.reduce(hash) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    /// The map line and the leaf and visibility digests.
    func summary() -> [String] {
        var lines = [
            "cmdump map \(path) leafs \(map.leafs.count) clusters \(map.clusterCount)"
                + " clusterbytes \(map.clusterBytes) areas \(map.areaCount) vised \(map.isVised ? 1 : 0)"
        ]
        var leafs = Self.fnvBasis
        for leaf in map.leafs {
            var writer = ByteWriter()
            writer.write(Int32(leaf.cluster))
            writer.write(Int32(leaf.area))
            leafs = Self.fnv(leafs, writer.bytes)
        }
        var pvs = Self.fnvBasis
        var bits = 0
        for cluster in 0..<map.clusterCount {
            let row = map.clusterVisibility(cluster)
            pvs = Self.fnv(pvs, row)
            bits += (0..<map.clusterCount).filter { ClipMap.row(row, shows: $0) }.count
        }
        lines.append("cmdump leafs \(Self.hex(leafs)) pvs \(Self.hex(pvs)) visible \(bits)")
        return lines
    }

    /// The 256 seeded points: each one's leaf, cluster, area and contents.
    ///
    /// - Throws: ``EngineError/drop(_:)`` if a query is out of range.
    func points() throws -> [String] {
        let (mins, maxs) = try map.modelBounds(try map.inlineModel(0))
        var state: UInt32 = 1
        var lines: [String] = []
        for index in 0..<256 {
            var point = Vector3.zero
            for axis in 0..<3 {
                state ^= state << 13
                state ^= state >> 17
                state ^= state << 5
                let fraction = Float(state >> 8) * (1.0 / 16_777_216.0)
                point[axis] = mins[axis] + (maxs[axis] - mins[axis]) * fraction
            }
            let leaf = map.pointLeaf(point)
            let contents = Int32(bitPattern: try map.pointContents(point).rawValue)
            lines.append(
                "cmdump point \(index) leaf \(leaf) cluster \(try map.leafCluster(leaf))"
                    + " area \(try map.leafArea(leaf)) contents \(contents)")
        }
        return lines
    }

    /// The floods: shut, then with each pair of areas opened alone (when `pairs`), then the chain of every
    /// neighbouring pair opened, and whether the first and last areas are joined.
    ///
    /// - Parameter pairs: Whether to print the floods with each pair open.
    /// - Returns: The lines.
    /// - Throws: ``EngineError/drop(_:)`` if an area is out of range.
    func floods(pairs: Bool) throws -> [String] {
        var areas = AreaPortals(map: map)
        var lines = [Self.floodLine("flood", -1, -1, areas)]
        let count = map.areaCount
        for first in 0..<count {
            for second in (first + 1)..<max(count, first + 1) {
                try areas.adjust(first, second, open: true)
                if pairs { lines.append(Self.floodLine("open", first, second, areas)) }
                try areas.adjust(first, second, open: false)
            }
        }
        if !pairs { lines.removeAll() }
        for area in 0..<max(count - 1, 0) { try areas.adjust(area, area + 1, open: true) }
        lines.append(Self.floodLine("chain", 0, count - 1, areas))
        let connected = count > 1 ? try areas.connected(0, count - 1) : true
        lines.append("cmdump connected \(connected ? 1 : 0)")
        return lines
    }

    /// Prints one flood line (`CM_DumpFloods`).
    ///
    /// - Parameters:
    ///   - label: What was opened.
    ///   - area1: The first area.
    ///   - area2: The second area.
    ///   - areas: The doors.
    /// - Returns: The line.
    static func floodLine(_ label: String, _ area1: Int, _ area2: Int, _ areas: AreaPortals) -> String {
        (["cmdump \(label) \(area1) \(area2)"] + areas.floodNumbers.map { "\($0)" }).joined(separator: " ")
    }

    /// Prints a digest as sixteen lower-case hexadecimal digits.
    ///
    /// - Parameter value: The digest.
    /// - Returns: The text.
    static func hex(_ value: UInt64) -> String {
        let digits = String(value, radix: 16)
        return String(repeating: "0", count: 16 - digits.count) + digits
    }
}
