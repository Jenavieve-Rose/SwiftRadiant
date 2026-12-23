// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: WriteFloat, WritePortalFile_r, WriteFaceFile_r and WritePortalFile, id's q3map/prtfile.c

/// The portal file vis reads, in id's `PRT1` text form (`WritePortalFile`).
struct PortalFileWriter {
    /// The file's text.
    let text: String

    /// Writes the counts, then each open leaf's passable portals, then its solid faces.
    ///
    /// - Parameters:
    ///   - tree: The world's tree after clusters are numbered.
    ///   - counts: The clusters, portals and solid faces from ``BSPTree/numberClusters()``.
    init(tree: BSPTree, counts: (clusters: Int, portals: Int, solidFaces: Int)) {
        var text = "PRT1\n\(counts.clusters)\n\(counts.portals)\n\(counts.solidFaces)\n"
        let leaves = tree.leaves(under: tree.head).filter { !tree.nodes[$0].isOpaque }
        for leaf in leaves { text += Self.portalLines(tree: tree, leaf: leaf) }
        for leaf in leaves { text += Self.faceLines(tree: tree, leaf: leaf) }
        self.text = text
    }

    /// The lines for the passable portals a leaf is in front of (`WritePortalFile_r`).
    ///
    /// - Parameters:
    ///   - tree: The tree.
    ///   - leaf: The leaf's number.
    /// - Returns: The lines.
    private static func portalLines(tree: BSPTree, leaf: Int) -> String {
        var text = ""
        for number in tree.nodes[leaf].portals {
            let portal = tree.portals[number]
            guard let winding = portal.winding, portal.nodes.front == leaf, tree.isPassable(number),
                let front = portal.nodes.front, let back = portal.nodes.back
            else { continue }
            let clusters = (tree.nodes[front].cluster, tree.nodes[back].cluster)
            let isBackwards = GeometryMath.dot(portal.normal, winding.plane.normal) < 0.99
            let (from, to) = isBackwards ? (clusters.1, clusters.0) : clusters
            text += "\(winding.points.count) \(from) \(to) "
            text += portal.isHint ? "1 " : "0 "
            text += points(winding.points) + "\n"
        }
        return text
    }

    /// The lines for the solid faces of a leaf, wound to face into it (`WriteFaceFile_r`).
    ///
    /// - Parameters:
    ///   - tree: The tree.
    ///   - leaf: The leaf's number.
    /// - Returns: The lines.
    private static func faceLines(tree: BSPTree, leaf: Int) -> String {
        var text = ""
        for number in tree.nodes[leaf].portals {
            let portal = tree.portals[number]
            guard let winding = portal.winding, !tree.isPassable(number) else { continue }
            let isFront = portal.nodes.front == leaf
            text += "\(winding.points.count) \(tree.nodes[leaf].cluster) "
            text += points(isFront ? winding.points : winding.points.reversed()) + "\n"
        }
        return text
    }

    /// Points as `( x y z ) ` groups.
    ///
    /// - Parameter points: The points.
    /// - Returns: The text.
    private static func points(_ points: [Vec3]) -> String {
        points.map { "(" + number($0.x) + number($0.y) + number($0.z) + ") " }.joined()
    }

    /// A coordinate as a whole number when within a thousandth of one, else with six decimals (`WriteFloat`).
    ///
    /// - Parameter value: The coordinate.
    /// - Returns: The text with a trailing space.
    private static func number(_ value: Float) -> String {
        let rounded = GeometryMath.rint(value)
        if abs(value - rounded) < 0.001 { return "\(Int(rounded)) " }
        return sixDecimals(value) + " "
    }

    /// A float written the way `printf` writes `%f`: six decimals, ties to even.
    ///
    /// A float times a million is exact in a double for any coordinate in the world, so rounding the product
    /// matches `printf`'s rounding of the exact value.
    ///
    /// - Parameter value: The value.
    /// - Returns: The text.
    static func sixDecimals(_ value: Float) -> String {
        let scaled = (Double(value).magnitude * 1_000_000).rounded(.toNearestOrEven)
        let whole = Int64(scaled) / 1_000_000
        let fraction = String(Int64(scaled) % 1_000_000)
        let sign = value.sign == .minus ? "-" : ""
        return sign + "\(whole)." + String(repeating: "0", count: 6 - fraction.count) + fraction
    }
}
