// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: patchInvert, Patch_Transpose, Patch_InsertColumn, Patch_InsertRow, Patch_RemoveColumn and Patch_RemoveRow, id's
// q3radiant/PMESH.CPP. Ours keep the curve's shape when points are added or taken away
public import RadiantMap

/// The points of a curve that are added or taken away together.
public enum PatchDirection: CaseIterable, Hashable, Sendable {
    /// Two more or fewer columns.
    case columns

    /// Two more or fewer rows.
    case rows
}

extension MapPatch {
    /// Returns the curve seen from its other side (`patchInvert`).
    ///
    /// Its picture is turned around too, so that writing on it can still be read. id's editor leaves it mirrored.
    ///
    /// - Returns: The new curve.
    public func turnedInsideOut() -> MapPatch {
        var new = self
        let places = columns.joined().lazy.map(\.textureCoordinate.x)
        let sum = (places.min() ?? 0) + (places.max() ?? 0)
        for column in columns.indices {
            new.columns[column].reverse()
            for row in new.columns[column].indices {
                let place = new.columns[column][row].textureCoordinate.x
                new.columns[column][row].textureCoordinate.x = (sum - place).tidied
            }
        }
        return new
    }

    /// Returns the same curve with its rows as columns (`Patch_Transpose`).
    ///
    /// - Returns: The new curve, which is seen from the same side.
    public func transposed() -> MapPatch {
        var new = self
        (new.width, new.height) = (height, width)
        new.columns = (0..<height).reversed().map { row in columns.map { $0[row] } }
        return new
    }

    /// Returns the curve with other points.
    ///
    /// - Parameter positions: The places of the points, column by column.
    /// - Returns: A curve with the texture, flags and settings of this one, whose texture coordinates are all 0.
    func replacingPoints(_ positions: [[MapPoint]]) -> MapPatch {
        var new = self
        (new.width, new.height) = (positions.count, positions.first?.count ?? 0)
        new.columns = positions.map { $0.map { MapPatchVertex(position: $0.tidied(), textureCoordinate: .zero) } }
        return new
    }

    /// The places of the points, column by column.
    var positions: [[MapPoint]] { columns.map { $0.map(\.position) } }

    /// A Boolean value that indicates whether the compilers read a curve with so many points: an odd number along each
    /// side, from 3 to 31.
    ///
    /// Maps from other editors can have others. What changes a curve leaves those as they are.
    public var hasProperSize: Bool {
        [width, height].allSatisfy { (3...PatchForm.mostPoints).contains($0) && !$0.isMultiple(of: 2) }
    }

    // MARK: More and fewer points

    /// Returns the same curve with two more columns or rows (`Patch_InsertColumn`, `Patch_InsertRow`).
    ///
    /// A span of three points becomes two spans with the same shape and the same picture.
    ///
    /// - Parameters:
    ///   - direction: What to add.
    ///   - near: The column or row whose span is divided, or `nil` for the longest one.
    /// - Returns: The new curve, or `nil` when it would have more points than the compilers read.
    public func inserting(_ direction: PatchDirection, near: Int? = nil) -> MapPatch? {
        guard direction == .columns else { return swapped.inserting(.columns, near: near)?.swapped }
        guard hasProperSize, width + 2 <= PatchForm.mostPoints else { return nil }
        let lengths = stride(from: 0, to: width - 2, by: 2).map { start in
            (0..<height).map { row in
                let points = (start...(start + 2)).map { columns[$0][row].position }
                return (points[1] - points[0]).length + (points[2] - points[1]).length
            }.max() ?? 0
        }
        // Of spans that are equally long, the first is divided.
        let longest = lengths.indices.max { lengths[$0] < lengths[$1] - 0.01 } ?? 0
        return dividing(span: near.map { min(max($0 / 2, 0), lengths.count - 1) } ?? longest)
    }

    /// Returns the curve with two fewer columns or rows (`Patch_RemoveColumn`, `Patch_RemoveRow`).
    ///
    /// Two spans become one, in the place where that changes the shape least. The curve's ends stay.
    ///
    /// - Parameters:
    ///   - direction: What to take away.
    ///   - near: The column or row beside which spans are joined, or `nil` for the best place.
    /// - Returns: The new curve, or `nil` when it has only one span.
    public func removing(_ direction: PatchDirection, near: Int? = nil) -> MapPatch? {
        guard direction == .columns else { return swapped.removing(.columns, near: near)?.swapped }
        guard hasProperSize, width >= 5 else { return nil }
        let joints = Array(stride(from: 2, to: width - 2, by: 2))
        let best =
            if let near {
                joints.min { abs($0 - near) < abs($1 - near) }
            } else {
                joints.min { change(joiningAt: $0) < change(joiningAt: $1) }
            }
        guard let best else { return nil }
        var new = self
        new.columns[best] = joined(at: best)
        new.columns.remove(at: best + 1)
        new.columns.remove(at: best - 1)
        new.width -= 2
        return new
    }

    /// The curve with rows and columns in each other's place, which is seen from its other side.
    private var swapped: MapPatch {
        var new = self
        (new.width, new.height) = (height, width)
        new.columns = (0..<height).map { row in columns.map { $0[row] } }
        return new
    }

    /// Returns the same curve with one span of columns divided in its middle.
    ///
    /// - Parameter span: The span, from 0.
    /// - Returns: The new curve.
    func dividing(span: Int) -> MapPatch {
        let start = span * 2
        let parts = (0..<height).map { row -> [MapPatchVertex] in
            let before = columns[start][row].middle(to: columns[start + 1][row])
            let after = columns[start + 1][row].middle(to: columns[start + 2][row])
            return [before, before.middle(to: after), after]
        }
        var new = self
        new.columns.replaceSubrange((start + 1)...(start + 1), with: (0..<3).map { part in parts.map { $0[part] } })
        new.width += 2
        return new
    }

    /// Returns the same curve with one span of columns or rows divided in its middle.
    ///
    /// - Parameters:
    ///   - direction: Whether columns or rows are added.
    ///   - span: The span, from 0.
    /// - Returns: The new curve.
    func dividing(_ direction: PatchDirection, span: Int) -> MapPatch {
        direction == .columns ? dividing(span: span) : swapped.dividing(span: span).swapped
    }

    /// Returns the points between the ends of two spans that are joined.
    ///
    /// - Parameter joint: The column that the spans share.
    /// - Returns: The points of the new span's middle column. Where a span had been divided, they are the old ones.
    private func joined(at joint: Int) -> [MapPatchVertex] {
        (0..<height).map { row in
            let near = (columns[joint - 1][row], columns[joint + 1][row])
            let far = (columns[joint - 2][row], columns[joint + 2][row])
            let position = near.0.position + near.1.position - (far.0.position + far.1.position) / 2
            let place =
                near.0.textureCoordinate + near.1.textureCoordinate
                - (far.0.textureCoordinate + far.1.textureCoordinate) / 2
            return MapPatchVertex(position: position.tidied(), textureCoordinate: place.tidied)
        }
    }

    /// Returns how much joining two spans would change the shape.
    ///
    /// - Parameter joint: The column that the spans share.
    /// - Returns: The farthest that a point on that column would move, and how uneven the two spans are.
    private func change(joiningAt joint: Int) -> Double {
        let middle = joined(at: joint)
        return (0..<height).map { row in
            let ends = (columns[joint - 2][row].position, columns[joint + 2][row].position)
            let near = (columns[joint - 1][row].position, columns[joint + 1][row].position)
            let point = (ends.0 + ends.1 + middle[row].position * 2) / 4
            let uneven = (near.0 * 2 - ends.0) - (near.1 * 2 - ends.1)
            return (point - columns[joint][row].position).length + uneven.length
        }.max() ?? 0
    }
}

extension MapPatchVertex {
    /// Returns the point halfway to another, in place and on the picture.
    ///
    /// - Parameter other: The other point.
    /// - Returns: The point between them.
    fileprivate func middle(to other: MapPatchVertex) -> MapPatchVertex {
        MapPatchVertex(
            position: (position + other.position) / 2,
            textureCoordinate: (textureCoordinate + other.textureCoordinate) / 2)
    }
}
