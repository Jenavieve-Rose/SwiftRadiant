// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: VisChopWinding and PassageChopWinding, id's q3map/visflow.c

extension VisWinding {
    /// The side of a plane a point lies on (`SIDE_FRONT`, `SIDE_BACK`, `SIDE_ON`).
    private enum Side: UInt8 {
        /// More than ``VisMath/onEpsilon`` in front.
        case front
        /// More than ``VisMath/onEpsilon`` behind.
        case back
        /// Within ``VisMath/onEpsilon`` of the plane.
        case on
    }

    /// Returns the part of the winding in front of a plane (`VisChopWinding`, `PassageChopWinding`).
    ///
    /// Both C functions do the same arithmetic and differ only in where the result is stored, which a value type
    /// makes moot. As in q3map, the winding comes back whole when no point is behind the plane, and also when the
    /// clipped winding would pass ``fixedCapacity`` points ("can't chop -- fall back to original").
    ///
    /// - Parameter split: The plane; its front is kept.
    /// - Returns: The kept part, or `nil` when no point is in front.
    func chopped(by split: VisPlane) -> VisWinding? {
        var dists = InlineArray<65, Float>(repeating: 0)
        var sides = InlineArray<65, Side>(repeating: .on)
        var front = 0
        var back = 0
        for index in 0..<count {
            let dot = split.distance(to: self[index])
            dists[index] = dot
            if Double(dot) > VisMath.onEpsilon {
                sides[index] = .front
                front += 1
            } else if Double(dot) < -VisMath.onEpsilon {
                sides[index] = .back
                back += 1
            } else {
                sides[index] = .on
            }
        }
        if back == 0 { return self }
        if front == 0 { return nil }
        sides[count] = sides[0]
        dists[count] = dists[0]
        return clipped(by: split, dists: dists, sides: sides)
    }

    /// Builds the clipped winding once the sides are known (the second loop of `VisChopWinding`).
    ///
    /// - Parameters:
    ///   - split: The plane.
    ///   - dists: Each point's distance from the plane, the first repeated after the last.
    ///   - sides: Each point's side, the first repeated after the last.
    /// - Returns: The clipped winding, or this one when the result would pass ``fixedCapacity`` points.
    private func clipped(
        by split: VisPlane, dists: borrowing InlineArray<65, Float>, sides: borrowing InlineArray<65, Side>
    ) -> VisWinding {
        var result = VisWinding()
        for index in 0..<count {
            let p1 = self[index]
            if result.count == Self.fixedCapacity { return self }
            let side = sides[index]
            let nextSide = sides[index + 1]
            if side == .on {
                result.append(p1)
                continue
            }
            if side == .front { result.append(p1) }
            if nextSide == .on || nextSide == side { continue }
            if result.count == Self.fixedCapacity { return self }
            let p2 = self[(index + 1) % count]
            let dot = dists[index] / (dists[index] - dists[index + 1])
            var mid = SIMD3<Float>(repeating: 0)
            for axis in 0..<3 {
                // avoid round off error when possible
                if split.normal[axis] == 1 {
                    mid[axis] = split.dist
                } else if split.normal[axis] == -1 {
                    mid[axis] = -split.dist
                } else {
                    mid[axis] = p1[axis] + dot * (p2[axis] - p1[axis])
                }
            }
            result.append(mid)
        }
        return result
    }
}
