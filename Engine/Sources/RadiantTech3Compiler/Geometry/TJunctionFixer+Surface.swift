// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: FixSurfaceJunctions, id's q3map/tjunction.c

extension TJunctionFixer {
    /// A face's vertices with the points other faces put on its edges, rotated so the start is between two
    /// edges that gained no point, and left as they are when no rotation does (`FixSurfaceJunctions`).
    ///
    /// q3map keeps each vertex's edge line in its lightmap `s` (`AddSurfaceEdges`), so a face that gets no
    /// lightmap keeps those numbers in the file: Ritual's do, -1 for an edge too short to be a line. An added
    /// vertex keeps what its slot of `FixSurfaceJunctions`' stack array last held, which
    /// ``GeometryCompile/fillJunctionSlots(_:)`` supplies later in entity order; the slots go in
    /// ``DrawSurface/junctionSlots``.
    ///
    /// - Parameters:
    ///   - verts: The face's vertices.
    ///   - edgeLines: Each edge's line, or -1.
    /// - Returns: The new vertices and their slots.
    func fixSurface(_ verts: [DrawVertex], edgeLines: [Int]) -> (verts: [DrawVertex], slots: [Int]) {
        var out: [DrawVertex] = []
        var originals: [Int] = []
        var slots: [Int] = []
        for index in verts.indices {
            let number = index < edgeLines.count ? edgeLines[index] : -1
            var original = verts[index]
            original.lightmap = SIMD2(Float(number), original.lightmap.y)
            slots.append(out.count)
            out.append(original)
            originals.append(index)
            guard number >= 0 else { continue }
            let second = verts[(index + 1) % verts.count]
            for vertex in inserted(on: lines[number], from: original, to: second) {
                slots.append(-1 - out.count)
                out.append(vertex)
                originals.append(index)
            }
        }
        let count = out.count
        var rotation = 0
        while rotation < count {
            if originals[(rotation + 1) % count] != originals[rotation]
                && originals[(rotation + count - 1) % count] != originals[(rotation + count - 2) % count]
            {
                break
            }
            rotation += 1
        }
        // id's centre vertex for a face no rotation suits is commented out, so such a face keeps its order.
        if rotation == 0 || rotation == count { return (out, slots) }
        return (out.indices.map { out[($0 + rotation) % count] }, out.indices.map { slots[($0 + rotation) % count] })
    }

    /// The points of a line strictly between an edge's ends, in the edge's direction, as vertices.
    ///
    /// - Parameters:
    ///   - line: The line.
    ///   - first: The edge's start.
    ///   - second: The edge's end.
    /// - Returns: The vertices, texture coordinates interpolated.
    private func inserted(on line: EdgeLine, from first: DrawVertex, to second: DrawVertex) -> [DrawVertex] {
        let start = GeometryMath.dot(first.xyz - line.origin, line.direction)
        let end = GeometryMath.dot(second.xyz - line.origin, line.direction)
        let forward = start < end
        let ordered = forward ? line.points : line.points.reversed()
        var result: [DrawVertex] = []
        for point in ordered {
            if forward
                ? point.intercept > end - GeometryConstants.onEpsilon
                : point.intercept < end + GeometryConstants.onEpsilon
            {
                break
            }
            guard
                forward
                    ? point.intercept > start + GeometryConstants.onEpsilon
                    : point.intercept < start - GeometryConstants.onEpsilon
            else { continue }
            var vertex = DrawVertex()
            vertex.xyz = point.xyz
            vertex.normal = first.normal
            // Worked out in `double` and stored once, as Ritual's x87 build does.
            let fraction = (Double(point.intercept) - Double(start)) / (Double(end) - Double(start))
            for axis in 0..<2 {
                let from = Double(first.st[axis])
                vertex.st[axis] = Float(from + fraction * (Double(second.st[axis]) - from))
            }
            result.append(vertex)
        }
        return result
    }
}
