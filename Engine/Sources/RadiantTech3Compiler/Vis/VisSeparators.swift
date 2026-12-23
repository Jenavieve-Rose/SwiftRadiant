// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ClipToSeperators, AddSeperators and CreatePassages, id's q3map/visflow.c

/// The separating planes between two windings, and the passages built from them.
enum VisSeparators {
    /// Returns the candidate separating plane through a source edge and a pass point, when it is one, facing the
    /// pass; the shared middle of `ClipToSeperators` and `AddSeperators`.
    ///
    /// The plane through the edge from source point `edge` to the next and pass point `point` separates when
    /// the source's other points lie on one side and the pass's other points on the other (some strictly).
    ///
    /// - Parameters:
    ///   - source: The source winding.
    ///   - edge: The edge's first point in the source.
    ///   - pass: The pass winding.
    ///   - point: The point in the pass.
    /// - Returns: The plane with the pass in front, or `nil` when it isn't a separating plane.
    static func plane(source: VisWinding, edge: Int, pass: VisWinding, point: Int) -> VisPlane? {
        let i = edge
        let j = point
        let l = (i + 1) % source.count
        let v1 = source[l] - source[i]
        let v2 = pass[j] - source[i]
        var normal = SIMD3<Float>(
            v1.y * v2.z - v1.z * v2.y, v1.z * v2.x - v1.x * v2.z, v1.x * v2.y - v1.y * v2.x)
        // if points don't make a valid plane, skip it
        var length = normal.x * normal.x + normal.y * normal.y + normal.z * normal.z
        if Double(length) < VisMath.onEpsilon { return nil }
        length = Float(1 / Double(length).squareRoot())
        normal.x *= length
        normal.y *= length
        normal.z *= length
        var plane = VisPlane(normal: normal, dist: VisMath.dot(pass[j], normal))
        // find out which side of the generated seperating plane has the source portal
        guard let sourceInFront = side(of: source, skipping: i, l, plane: plane) else {
            return nil  // planar with source portal
        }
        // flip the normal if the source portal is backwards
        if sourceInFront { plane = plane.flipped }
        // if all of the pass portal points are now on the positive side, this is the seperating plane
        var front = 0
        for k in 0..<pass.count where k != j {
            let d = Double(plane.distance(to: pass[k]))
            if d < -VisMath.onEpsilon { return nil }  // points on negative side, not a seperating plane
            if d > VisMath.onEpsilon { front += 1 }
        }
        return front == 0 ? nil : plane  // planar with seperating plane when nothing is in front
    }

    /// Returns the side of a plane a winding's first point off it lies on, skipping the two points of an edge.
    ///
    /// - Parameters:
    ///   - winding: The winding.
    ///   - first: A point to skip.
    ///   - second: Another point to skip.
    ///   - plane: The plane.
    /// - Returns: `true` for in front, `false` for behind, `nil` when every point is on the plane.
    private static func side(of winding: VisWinding, skipping first: Int, _ second: Int, plane: VisPlane) -> Bool? {
        for k in 0..<winding.count where k != first && k != second {
            let d = Double(plane.distance(to: winding[k]))
            if d < -VisMath.onEpsilon { return false }
            if d > VisMath.onEpsilon { return true }
        }
        return nil
    }

    /// Returns the separating planes between two windings, one at most for each source edge (`AddSeperators`).
    ///
    /// - Parameters:
    ///   - source: The source winding.
    ///   - pass: The pass winding.
    ///   - flip: Whether to turn each plane to face the source (`flipclip`).
    /// - Returns: The planes.
    static func planes(source: VisWinding, pass: VisWinding, flip: Bool) -> [VisPlane] {
        var planes: [VisPlane] = []
        for i in 0..<source.count {
            for j in 0..<pass.count {
                guard let plane = plane(source: source, edge: i, pass: pass, point: j) else { continue }
                planes.append(flip ? plane.flipped : plane)
                break
            }
        }
        return planes
    }
}

extension VisPortalGraph {
    /// Returns a portal's passages: for each portal of the cluster it leads into, the portals that can be seen
    /// through both (`CreatePassages`).
    ///
    /// A portal can be seen through a passage when it might be seen from both portals and some of it survives
    /// clipping by every separating plane between them.
    ///
    /// - Parameters:
    ///   - portal: The one-way portal.
    ///   - floods: Every portal's `portalflood` row.
    /// - Returns: One `cansee` row for each portal of the neighbour cluster, in its order.
    func passages(of portal: Int, floods: [[UInt64]]) -> [[UInt64]] {
        let winding = portals[portal].winding
        return clusterPortals[portals[portal].leaf].map { target in
            let separators =
                VisSeparators.planes(source: winding, pass: portals[target].winding, flip: false)
                + VisSeparators.planes(source: portals[target].winding, pass: winding, flip: true)
            var cansee = [UInt64](repeating: 0, count: words)
            for word in 0..<words {
                var bits = floods[target][word] & floods[portal][word]
                while bits != 0 {
                    let index = word * 64 + bits.trailingZeroBitCount
                    bits &= bits - 1
                    if survives(portals[index], separators) { cansee[word] |= 1 << UInt64(index & 63) }
                }
            }
            return cansee
        }
    }

    /// Returns `true` if part of a portal is in front of every separating plane; otherwise, `false`.
    ///
    /// A quick pass drops the portal when its sphere is behind a plane or no point is in front of one; then the
    /// winding is clipped by each plane in turn (`PassageChopWinding`).
    ///
    /// - Parameters:
    ///   - portal: The portal.
    ///   - separators: The planes.
    /// - Returns: Whether something survives.
    private func survives(_ portal: VisPortal, _ separators: [VisPlane]) -> Bool {
        for plane in separators {
            // if completely at the back of the seperator plane
            if Double(plane.distance(to: portal.origin)) < Double(-portal.radius) + VisMath.onEpsilon { return false }
            var anyFront = false
            for n in 0..<portal.winding.count where Double(plane.distance(to: portal.winding[n])) > VisMath.onEpsilon {
                anyFront = true
                break
            }
            if !anyFront { return false }  // no points are at the front of the seperator
        }
        var winding = portal.winding
        for plane in separators {
            guard let chopped = winding.chopped(by: plane) else { return false }
            winding = chopped
        }
        return true
    }
}
