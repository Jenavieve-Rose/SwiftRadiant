// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LoadPortals, id's q3map/vis.c; WritePortalFile, id's q3map/prtfile.c
public import RadiantFoundation

/// The portals between a map's clusters, which the visibility stage reads (`name.prt`, the `PRT1` file).
///
/// The geometry stage makes one, in memory or as text; ``VisibilityCompiler`` turns it into the cluster
/// visibility rows of the BSP's visibility lump.
///
/// ```swift
/// let portals = try PortalFile(bytes: Array(text.utf8), file: "swamp1.prt")
/// let visibility = try await VisibilityCompiler.compile(portals)
/// ```
public struct PortalFile: Equatable, Sendable {
    /// The first word of the file (`PORTALFILE`).
    public static let magic = "PRT1"

    /// The most points a portal or face may have (`MAX_POINTS_ON_WINDING`).
    public static let maximumPoints = 64

    /// The most portals that may bound one cluster (`MAX_PORTALS_ON_LEAF`).
    public static let maximumPortalsOnCluster = 128

    /// The most one-way portals the stage can follow, two for each portal in the file (`MAX_PORTALS`).
    public static let maximumOneWayPortals = 32768

    /// A gap between two clusters that can be seen through.
    public struct Portal: Equatable, Sendable {
        /// The polygon's corners, in the order the file lists them.
        public var points: [SIMD3<Float>]

        /// The cluster on the side the polygon's winding faces away from (the first cluster in the file).
        public var frontCluster: Int

        /// The cluster on the other side (the second cluster in the file).
        public var backCluster: Int

        /// A Boolean value that indicates whether a hint brush made the portal; leaf merging never crosses one.
        public var isHint: Bool

        /// Creates a portal.
        ///
        /// - Parameters:
        ///   - points: The polygon's corners, 3 to ``PortalFile/maximumPoints``.
        ///   - frontCluster: The first cluster.
        ///   - backCluster: The second cluster.
        ///   - isHint: Whether a hint brush made the portal.
        public init(points: [SIMD3<Float>], frontCluster: Int, backCluster: Int, isHint: Bool = false) {
            self.points = points
            self.frontCluster = frontCluster
            self.backCluster = backCluster
            self.isHint = isHint
        }
    }

    /// A solid face bounding a cluster, which only leaf merging reads.
    public struct Face: Equatable, Sendable {
        /// The polygon's corners.
        public var points: [SIMD3<Float>]

        /// The cluster the face bounds.
        public var cluster: Int

        /// Creates a face.
        ///
        /// - Parameters:
        ///   - points: The polygon's corners.
        ///   - cluster: The cluster the face bounds.
        public init(points: [SIMD3<Float>], cluster: Int) {
            self.points = points
            self.cluster = cluster
        }
    }

    /// The number of clusters (`portalclusters`).
    public var clusterCount: Int

    /// The portals, each one between two clusters.
    public var portals: [Portal]

    /// The solid faces.
    public var faces: [Face]

    /// Creates a portal file.
    ///
    /// - Parameters:
    ///   - clusterCount: The number of clusters.
    ///   - portals: The portals.
    ///   - faces: The solid faces.
    public init(clusterCount: Int, portals: [Portal], faces: [Face] = []) {
        self.clusterCount = clusterCount
        self.portals = portals
        self.faces = faces
    }

    /// Checks the limits `LoadPortals` checks, and those it would overrun memory without checking.
    ///
    /// q3map lets a cluster number equal the cluster count and a winding have fewer than 3 points; both read
    /// past their memory, so here they throw.
    ///
    /// - Parameter file: The name errors carry.
    /// - Throws: ``MalformedDataError`` naming the first broken limit.
    public func validate(file: String) throws(MalformedDataError) {
        func fail(_ reason: String, _ index: Int) -> MalformedDataError {
            MalformedDataError(file: file, section: "portal \(index)", offset: 0, reason: reason)
        }
        if clusterCount < 0 { throw fail("negative cluster count", 0) }
        if portals.count * 2 > Self.maximumOneWayPortals { throw fail("too many portals (MAX_PORTALS)", 0) }
        var portalsOnCluster = [Int](repeating: 0, count: clusterCount)
        for (index, portal) in portals.enumerated() {
            if !(3...Self.maximumPoints).contains(portal.points.count) {
                throw fail("portal has \(portal.points.count) points", index)
            }
            for cluster in [portal.frontCluster, portal.backCluster] {
                guard (0..<clusterCount).contains(cluster) else { throw fail("cluster \(cluster) out of range", index) }
                portalsOnCluster[cluster] += 1
                if portalsOnCluster[cluster] > Self.maximumPortalsOnCluster {
                    throw fail("Leaf with too many portals", index)
                }
            }
        }
        for (index, face) in faces.enumerated() {
            if !(3...Self.maximumPoints).contains(face.points.count) {
                throw MalformedDataError(file: file, section: "face \(index)", offset: 0, reason: "bad point count")
            }
            guard (0..<clusterCount).contains(face.cluster) else {
                throw MalformedDataError(file: file, section: "face \(index)", offset: 0, reason: "bad cluster")
            }
        }
    }
}
