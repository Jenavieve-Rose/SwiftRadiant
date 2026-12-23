// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: InsertPointOnEdge, AddEdge and FixSurfaceJunctions, id's q3map/tjunction.c

extension TJunctionFixer {
    /// Adds an edge now when axial, or leaves it for later.
    ///
    /// - Parameters:
    ///   - start: The edge's start.
    ///   - end: The edge's end.
    ///   - deferred: The edges left for later.
    mutating func addOrDefer(_ start: Vec3, _ end: Vec3, deferred: inout [Deferred]) {
        if add(start, end, nonAxial: false) == Self.deferredEdge {
            deferred.append(Deferred(start: start, end: end, owner: nil))
        }
    }

    /// Puts an edge's two points on the first line they both lie on, or on a new line (`AddEdge`).
    ///
    /// The test for an axial edge, `fabs(dir[0] + dir[1] + dir[2]) != 1.0`, sums in `double` as Ritual's x87
    /// build does: a direction such as (2/3, 2/3, -1/3) sums to exactly 1 in `float` but not in `double`, and
    /// only the `double` sum gives `homes2evil.bsp`'s t-junction vertices.
    ///
    /// - Parameters:
    ///   - start: The edge's start.
    ///   - end: The edge's end.
    ///   - nonAxial: Whether a non-axial edge may make a line now.
    /// - Returns: The line's number, -1 for an edge too short, or ``deferredEdge``.
    @discardableResult
    mutating func add(_ start: Vec3, _ end: Vec3, nonAxial: Bool) -> Int {
        let (direction, length) = GeometryMath.normalize(end - start)
        if length < 0.1 { return -1 }
        let sum = Double(direction.x) + Double(direction.y) + Double(direction.z)
        if !nonAxial && abs(sum) != 1 { return Self.deferredEdge }
        if let found = firstLine(through: start, end) {
            insert(start, on: found)
            insert(end, on: found)
            return found
        }
        let (first, second) = Self.normalVectors(direction)
        let line = EdgeLine(
            normals: (first, second), distances: (GeometryMath.dot(start, first), GeometryMath.dot(start, second)),
            origin: start, direction: direction)
        lines.append(line)
        let number = lines.count - 1
        if let key = Self.axialKey(direction: direction, point: start) {
            axialCells[key, default: []].append(number)
        } else {
            otherLines.append(number)
        }
        insert(start, on: number)
        insert(end, on: number)
        return number
    }

    /// The lowest-numbered line both points lie on, searching only lines that could hold them.
    ///
    /// - Parameters:
    ///   - start: One point.
    ///   - end: The other.
    /// - Returns: The line's number, if any.
    private func firstLine(through start: Vec3, _ end: Vec3) -> Int? {
        var best: Int?
        for axis in 0..<3 {
            let (first, second) = Self.otherAxes(axis)
            for a in Int32((start[first] - 1).rounded(.down))...Int32((start[first] + 1).rounded(.down)) {
                for b in Int32((start[second] - 1).rounded(.down))...Int32((start[second] + 1).rounded(.down)) {
                    for line in axialCells[SIMD3(Int32(axis), a, b)] ?? [] where line < (best ?? Int.max) {
                        if holds(line, start, end) { best = line }
                    }
                }
            }
        }
        for line in otherLines {
            if line >= (best ?? Int.max) { break }
            if holds(line, start, end) { best = line }
        }
        return best
    }

    /// Whether both points lie within a quarter unit of a line's two planes (the test in `AddEdge`).
    ///
    /// - Parameters:
    ///   - number: The line's number.
    ///   - start: One point.
    ///   - end: The other.
    /// - Returns: Whether the line holds them.
    private func holds(_ number: Int, _ start: Vec3, _ end: Vec3) -> Bool {
        let line = lines[number]
        for point in [start, end] {
            let first = GeometryMath.dot(point, line.normals.0) - line.distances.0
            if first < -Self.pointOnLineEpsilon || first > Self.pointOnLineEpsilon { return false }
            let second = GeometryMath.dot(point, line.normals.1) - line.distances.1
            if second < -Self.pointOnLineEpsilon || second > Self.pointOnLineEpsilon { return false }
        }
        return true
    }

    /// The cell of an axial line, by its axis and its other two coordinates; nil when not axial.
    ///
    /// - Parameters:
    ///   - direction: The line's direction.
    ///   - point: A point on the line.
    /// - Returns: The key.
    private static func axialKey(direction: Vec3, point: Vec3) -> SIMD3<Int32>? {
        guard let axis = (0..<3).first(where: { abs(direction[$0]) == 1 }) else { return nil }
        let (first, second) = otherAxes(axis)
        guard direction[first] == 0 && direction[second] == 0 else { return nil }
        return SIMD3(Int32(axis), Int32(point[first].rounded(.down)), Int32(point[second].rounded(.down)))
    }

    /// The two axes other than one.
    ///
    /// - Parameter axis: The axis.
    /// - Returns: The other two, in order.
    private static func otherAxes(_ axis: Int) -> (Int, Int) {
        axis == 0 ? (1, 2) : (axis == 1 ? (0, 2) : (0, 1))
    }

    /// Adds a point to a line's sorted points unless one is within a quarter unit (`InsertPointOnEdge`).
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - number: The line's number.
    private mutating func insert(_ point: Vec3, on number: Int) {
        let intercept = GeometryMath.dot(point - lines[number].origin, lines[number].direction)
        var place = lines[number].points.count
        for (index, existing) in lines[number].points.enumerated() {
            let gap = intercept - existing.intercept
            if gap > -Self.linePositionEpsilon && gap < Self.linePositionEpsilon { return }
            if intercept < existing.intercept {
                place = index
                break
            }
        }
        lines[number].points.insert((intercept, point), at: place)
    }
}
