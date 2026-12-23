// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: BasePortalVis (with its commented-out farplane test) and SimpleFlood, id's q3map/visflow.c

extension VisPortalGraph {
    /// Returns the portals a portal might see, a rough first bound on its visibility (`BasePortalVis`).
    ///
    /// A portal is in front (`portalfront`) when some point of it is in front of this portal's plane and some
    /// point of this portal is in front of its plane (not behind it). The result (`portalflood`) is the front
    /// portals reachable from this portal's neighbour through front portals.
    ///
    /// With a far plane, a portal whose sphere lies wholly beyond it is never in front (see
    /// ``isBeyond(_:_:farplane:)``).
    ///
    /// - Parameters:
    ///   - portal: The one-way portal.
    ///   - farplane: How far the far plane is, or `nil` for none.
    /// - Returns: Its `portalflood` row of ``words`` words.
    func baseVisibility(of portal: Int, farplane: Float? = nil) -> [UInt64] {
        let base = portals[portal]
        var front = [UInt64](repeating: 0, count: words)
        for (index, other) in portals.enumerated() where index != portal {
            if let farplane, Self.isBeyond(base, other, farplane: farplane) { continue }
            if !Self.anyPoint(of: other.winding, where: { Double(base.plane.distance(to: $0)) > VisMath.onEpsilon }) {
                continue  // no points on front
            }
            if !Self.anyPoint(of: base.winding, where: { Double(other.plane.distance(to: $0)) < -VisMath.onEpsilon }) {
                continue  // no points on front
            }
            PortalBits.set(&front, index)
        }
        return simpleFlood(from: base.leaf, front: front)
    }

    /// Returns `true` if a portal is beyond the far plane of another; otherwise, `false`.
    ///
    /// This is id's commented-out test in `BasePortalVis`, with the spheres' radii added to the distance
    /// rather than taken from it: that is the form whose output is byte for byte the lump Ritual's compilers
    /// write with a far plane (Ritual's fast vis of swamp1 at 1800). The length is summed in `double` from
    /// `float` squares, as `VectorLength` does; the bound is a `float`.
    ///
    /// - Parameters:
    ///   - base: The portal looking.
    ///   - other: The portal looked at.
    ///   - farplane: How far the far plane is.
    /// - Returns: Whether the centres are further apart than the far plane and both radii.
    static func isBeyond(_ base: VisPortal, _ other: VisPortal, farplane: Float) -> Bool {
        let dir = base.origin - other.origin
        var length = 0.0
        length += Double(dir.x * dir.x)
        length += Double(dir.y * dir.y)
        length += Double(dir.z * dir.z)
        let bound: Float = farplane + (base.radius + other.radius)
        return length.squareRoot() > Double(bound)
    }

    /// Returns `true` if a point of a winding passes a test; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - winding: The winding.
    ///   - test: The test.
    /// - Returns: Whether some point passes.
    private static func anyPoint(of winding: VisWinding, where test: (SIMD3<Float>) -> Bool) -> Bool {
        for index in 0..<winding.count where test(winding[index]) { return true }
        return false
    }

    /// Floods from a cluster through the front portals (`SimpleFlood`).
    ///
    /// q3map recurses; the set it reaches doesn't depend on the order, so this walks an explicit stack, which
    /// keeps deep floods off the task's own stack.
    ///
    /// - Parameters:
    ///   - cluster: The cluster to start in.
    ///   - front: The portals that may be crossed.
    /// - Returns: The portals reached.
    private func simpleFlood(from cluster: Int, front: [UInt64]) -> [UInt64] {
        var flood = [UInt64](repeating: 0, count: words)
        var pending = [cluster]
        while let leaf = pending.popLast() {
            for portal in clusterPortals[leaf] {
                if !PortalBits.test(front, portal) || PortalBits.test(flood, portal) { continue }
                PortalBits.set(&flood, portal)
                pending.append(portals[portal].leaf)
            }
        }
        return flood
    }
}
