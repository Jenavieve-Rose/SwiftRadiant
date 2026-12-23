// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the TC.2 checks of the map compiler plan, against Ritual's own BSP files

import RadiantBSP
import RadiantFoundation

/// The measures that compare a compile of the BSP stage with the retail BSP built from the same source.
struct OracleComparison {
    /// Our compile, loaded.
    let ours: BSPMap

    /// Ritual's file.
    let oracle: BSPMap

    /// Each entity's key/value pairs as one sorted line.
    ///
    /// - Parameter text: The entity lump.
    /// - Returns: A line per entity, sorted.
    static func entityLines(_ text: String) -> [String] {
        var lines: [String] = []
        for block in text.split(separator: "}") {
            var pairs: [String] = []
            for line in block.split(separator: "\n") {
                let parts = line.split(separator: "\"", omittingEmptySubsequences: false)
                guard parts.count >= 5 else { continue }
                pairs.append("\(parts[1])=\(parts[3])")
            }
            if !pairs.isEmpty { lines.append(pairs.sorted().joined(separator: " ")) }
        }
        return lines.sorted()
    }

    /// The entities only one side has, as sorted lines.
    var entityDifference: (ours: [String], oracle: [String]) {
        let (mine, theirs) = (Self.entityLines(ours.entities), Self.entityLines(oracle.entities))
        return (Self.subtracting(theirs, from: mine), Self.subtracting(mine, from: theirs))
    }

    /// The lumps that have records, of those the BSP stage writes.
    ///
    /// - Parameter map: The map.
    /// - Returns: The lump names.
    static func filledLumps(_ map: BSPMap) -> Set<String> {
        let counts: [(String, Int)] = [
            ("shaders", map.shaders.count), ("planes", map.planes.count), ("lightmaps", map.lightmaps.count),
            ("surfaces", map.surfaces.count), ("drawVerts", map.drawVerts.count),
            ("drawIndexes", map.drawIndexes.count), ("leafBrushes", map.leafBrushes.count),
            ("leafSurfaces", map.leafSurfaces.count), ("leafs", map.leafs.count), ("nodes", map.nodes.count),
            ("brushSides", map.brushSides.count), ("brushes", map.brushes.count), ("fogs", map.fogs.count),
            ("models", map.models.count), ("entities", map.entities.utf8.count),
            ("lightDefs", map.lightDefs.count),
        ]
        return Set(counts.filter { $0.1 > 0 }.map(\.0))
    }

    /// The shader names each side uses.
    var shaderNames: (ours: Set<String>, oracle: Set<String>) {
        (Set(ours.shaders.map { $0.name.lowercased() }), Set(oracle.shaders.map { $0.name.lowercased() }))
    }

    /// Each brush as the sorted set of its sides' planes, to the bit.
    ///
    /// - Parameter map: The map.
    /// - Returns: A line per brush, sorted.
    static func brushPlanes(_ map: BSPMap) -> [String] {
        map.brushes.map { brush in
            let sides = (brush.firstSide..<brush.firstSide + brush.sideCount).map { index in
                let plane = map.planes[map.brushSides[index].plane]
                let values = [plane.normal.x, plane.normal.y, plane.normal.z, plane.distance]
                return values.map { String($0.bitPattern, radix: 16) }.joined(separator: ",")
            }
            return Set(sides).sorted().joined(separator: " ")
        }.sorted()
    }

    /// How many brushes of the retail file have a brush of ours with the same planes.
    var matchingBrushes: Int {
        Self.brushPlanes(oracle).count - Self.subtracting(Self.brushPlanes(ours), from: Self.brushPlanes(oracle)).count
    }

    /// How far apart each model's bounds are on the two sides, in units, along the worst axis.
    var boundsDifferences: [Float] {
        zip(ours.models, oracle.models).map { mine, theirs in
            var largest: Float = 0
            for axis in 0..<3 {
                largest = max(largest, abs(mine.mins[axis] - theirs.mins[axis]))
                largest = max(largest, abs(mine.maxs[axis] - theirs.maxs[axis]))
            }
            return largest
        }
    }

    /// The largest difference between the two sides' inline-model bounds, in units.
    var largestBoundsDifference: Float { boundsDifferences.max() ?? 0 }

    /// The models whose bounds are not Ritual's to the bit.
    var modelsWithOtherBounds: Int { boundsDifferences.count { $0 != 0 } }

    /// The elements of a sorted list not matched one for one in another.
    ///
    /// - Parameters:
    ///   - other: The elements to take away.
    ///   - list: The list.
    /// - Returns: What is left, sorted.
    static func subtracting(_ other: [String], from list: [String]) -> [String] {
        var counts: [String: Int] = [:]
        for item in other { counts[item, default: 0] += 1 }
        var left: [String] = []
        for item in list {
            if let count = counts[item], count > 0 { counts[item] = count - 1 } else { left.append(item) }
        }
        return left
    }
}
