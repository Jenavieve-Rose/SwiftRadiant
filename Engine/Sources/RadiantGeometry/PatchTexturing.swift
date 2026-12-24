// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Patch_Naturalize, Patch_FitTexturing and Patch_CapTexture, id's q3radiant/PMESH.CPP. Ours measure along the
// curve and not along its control points, put the picture upright, and don't divide by 0 where a side is one point
public import RadiantMap

extension MapPatch {
    /// The side of the grid that the top of a picture lies on.
    private enum Up {
        /// The last row.
        case lastRow

        /// The first row.
        case firstRow

        /// The last column.
        case lastColumn

        /// The first column.
        case firstColumn
    }

    // MARK: Placing

    /// Returns the curve with its picture as large as on a wall (`Patch_Naturalize`).
    ///
    /// Lengths are measured along the curve, on its longest row and column. The picture stands upright, as far as the
    /// curve has an upright side, and can be read from the front.
    ///
    /// ```swift
    /// let pipe = pipe.laidNaturally(pictureSize: facts.size, scale: profile.textureScale)
    /// ```
    ///
    /// - Parameters:
    ///   - size: The picture's width and height in pixels.
    ///   - scale: How many of the map's units a pixel covers.
    /// - Returns: The new curve.
    public func laidNaturally(pictureSize size: SIMD2<Double>, scale: Double) -> MapPatch {
        guard hasProperSize else { return self }
        let rows = (0..<height).map { row in columns.map { $0[row].position } }
        return laid(across: Self.places(alongLongestOf: rows), along: Self.places(alongLongestOf: positions)) { _ in
            1 / (size * scale)
        }
    }

    /// Returns the curve with its picture a number of times across it (`Patch_FitTexturing`).
    ///
    /// The picture stands upright, as ``laidNaturally(pictureSize:scale:)`` puts it.
    ///
    /// - Parameter times: How many times the picture shows, across and down.
    /// - Returns: The new curve.
    public func fitted(times: SIMD2<Double>) -> MapPatch {
        guard hasProperSize else { return self }
        return laid(across: (0..<width).map(Double.init), along: (0..<height).map(Double.init)) { times / $0 }
    }

    /// Returns a flat curve with its picture as it would lie on a wall in its place (`Patch_CapTexture`).
    ///
    /// - Parameters:
    ///   - size: The picture's width and height in pixels.
    ///   - scale: How many of the map's units a pixel covers.
    /// - Returns: The new curve.
    public func laidFlat(pictureSize size: SIMD2<Double>, scale: Double) -> MapPatch {
        guard let normal = area.unit else { return laidNaturally(pictureSize: size, scale: scale) }
        let plane = FacePlane(normal: normal, distance: 0)
        let projection = MapFaceProjection.unturned(
            in: .standard, facing: plane, scale: SIMD2(repeating: scale), pictureSize: size)
        let placement = TexturePlacement(projection, on: plane, dialect: .everything)
        var new = self
        for column in columns.indices {
            for row in columns[column].indices {
                let place = placement.coordinate(at: columns[column][row].position, pictureSize: size)
                new.columns[column][row].textureCoordinate = place.tidied
            }
        }
        return new
    }

    /// Returns the curve with coordinates made of a number for each column and one for each row.
    ///
    /// - Parameters:
    ///   - across: The columns' numbers, which begin with 0 and grow.
    ///   - along: The rows' numbers, likewise.
    ///   - factor: Returns what to multiply the coordinates with. It gets the largest ones, or 1 instead of 0.
    /// - Returns: The new curve.
    private func laid(
        across: [Double], along: [Double], factor: (SIMD2<Double>) -> SIMD2<Double>
    ) -> MapPatch {
        guard let width = across.last, let height = along.last else { return self }
        let up = up
        let place = { (column: Int, row: Int) -> SIMD2<Double> in
            switch up {
            case .lastRow: [across[column], height - along[row]]
            case .firstRow: [width - across[column], along[row]]
            case .lastColumn: [height - along[row], width - across[column]]
            case .firstColumn: [along[row], across[column]]
            }
        }
        let isTurned = up == .lastColumn || up == .firstColumn
        let largest: SIMD2<Double> = isTurned ? [height, width] : [width, height]
        let factor = factor(largest.replacing(with: 1, where: largest .== 0))
        var new = self
        for column in columns.indices {
            for row in columns[column].indices {
                new.columns[column][row].textureCoordinate = (place(column, row) * factor).tidied
            }
        }
        return new
    }

    // MARK: Measuring

    /// The side of the grid that is highest in the map, or farthest north when none is.
    private var up: Up {
        let points = positions
        guard let first = points.first, let last = points.last else { return .lastRow }
        let across = zip(first, last).reduce(MapPoint.zero) { $0 + $1.1 - $1.0 }
        let along = points.reduce(MapPoint.zero) { $0 + ($1.last ?? .zero) - ($1.first ?? .zero) }
        let slope = { (way: MapPoint) in abs(way.unit?.z ?? 0) }
        let isTurned = along.unit == nil && across.unit != nil || slope(across) > slope(along) + 1e-6
        guard let way = (isTurned ? across : along).unit else { return .lastRow }
        let sign = [way.z, way.y, way.x].first { abs($0) > 1e-6 } ?? 1
        if isTurned { return sign > 0 ? .lastColumn : .firstColumn }
        return sign > 0 ? .lastRow : .firstRow
    }

    /// The sum of the control grid's squares, each as a vector that points where it faces and is as long as its size.
    var area: MapPoint {
        var sum = MapPoint.zero
        for column in 1..<max(1, width) {
            for row in 1..<max(1, height) {
                let (low, high) = (columns[column - 1][row - 1].position, columns[column][row].position)
                let (right, left) = (columns[column][row - 1].position, columns[column - 1][row].position)
                sum += (high - low).cross(left - right) / 2
            }
        }
        return sum
    }

    /// Measures the longest of some lines of control points.
    ///
    /// - Parameter lines: The lines.
    /// - Returns: A coordinate for each point, so that a picture isn't stretched along the curve.
    private static func places(alongLongestOf lines: [[MapPoint]]) -> [Double] {
        lines.map(places).max { ($0.last ?? 0) < ($1.last ?? 0) } ?? []
    }

    /// Measures a curve.
    ///
    /// - Parameter line: Its control points.
    /// - Returns: How far along the curve each point on it is, and for each point between them the number with which the
    ///   middle of its span gets the right one too.
    private static func places(along line: [MapPoint]) -> [Double] {
        var places = [0.0]
        for start in stride(from: 0, to: line.count - 2, by: 2) {
            let (first, second) = halves(of: line[start], line[start + 1], line[start + 2])
            let from = places[start]
            let end = from + first + second
            places += [min(max(2 * (from + first) - (from + end) / 2, from), end), end]
        }
        return places
    }

    /// Measures both halves of one span of a curve.
    ///
    /// - Parameters:
    ///   - start: Where it begins.
    ///   - control: The point between.
    ///   - end: Where it ends.
    /// - Returns: Their lengths.
    private static func halves(of start: MapPoint, _ control: MapPoint, _ end: MapPoint) -> (Double, Double) {
        let steps = 64
        var (lengths, last) = ([0.0, 0.0], start)
        for step in 1...steps {
            let part = Double(step) / Double(steps)
            let rest = 1 - part
            let point = start * (rest * rest) + control * (2 * part * rest) + end * (part * part)
            lengths[step > steps / 2 ? 1 : 0] += (point - last).length
            last = point
        }
        return (lengths[0], lengths[1])
    }
}

extension SIMD2<Double> {
    /// The numbers without the last digits of a sum's rounding.
    var tidied: Self { Self(x.tidied, y.tidied) }
}
