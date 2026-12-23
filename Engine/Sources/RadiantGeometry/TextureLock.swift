// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: RotateFaceTexture, id's q3radiant/SELECT.CPP; Face_MoveTexture, id's q3radiant/Brush.cpp;
// Face_MoveTexture_BrushPrimit and RotateFaceTexture_BrushPrimit, id's q3radiant/brush_primit.cpp
import Foundation
import RadiantMap

/// Keeps a texture in place on a wall that changes.
///
/// Valve's format and brush primitives can say any placement. The oldest format can't say one whose rows aren't at
/// right angles to its columns, along the axis the wall faces most. It then gets the closest it can say, which is
/// right in the middle of the wall.
struct TextureLock {
    /// The change to the wall.
    let change: MapTransform

    /// The wall's plane before the change.
    let before: FacePlane

    /// The wall's plane after it.
    let after: FacePlane

    /// The wall's middle before the change.
    let center: MapPoint

    /// How the map's game reads the numbers.
    let dialect: MapDialect

    /// Returns the placement that shows after the change what another showed before it.
    ///
    /// - Parameter projection: The placement before.
    /// - Returns: The new one, in the same format.
    func locked(_ projection: MapFaceProjection) -> MapFaceProjection {
        let old = TexturePlacement(projection, on: before, dialect: dialect)
        let rows = [old.horizontal, old.vertical].map { row in
            let factors = change.carried(SIMD3(row.x, row.y, row.z))
            // The row's new factors give the old place at the wall's middle.
            let place = (row * SIMD4(center, 1)).sum()
            return SIMD4(factors, place - factors.dot(change(center)))
        }
        switch projection {
        case .standard(let standard):
            if change.isMove, before.textureAxis == after.textureAxis { return moved(standard) }
            return fitted(standard, to: rows)
        case .valve(let valve): return .valve(turned(valve))
        case .primitive: return .primitive(matrix(rows))
        }
    }

    /// Returns the placement for a game's format when the texture turns with its wall but isn't held in place.
    ///
    /// Only Valve's axes need it: after a turn they could otherwise point out of the wall.
    ///
    /// - Parameters:
    ///   - projection: The placement before.
    ///   - change: The change to the wall.
    /// - Returns: The new one.
    static func unlocked(_ projection: MapFaceProjection, by change: MapTransform) -> MapFaceProjection {
        guard case .valve(var valve) = projection, change.isRigid, !change.isMove else { return projection }
        valve.horizontal = change.turned(valve.horizontal).tidied(parts: 1e9)
        valve.vertical = change.turned(valve.vertical).tidied(parts: 1e9)
        return .valve(valve)
    }

    // MARK: Each format

    /// Turns and stretches Valve's axes.
    ///
    /// - Parameter old: The placement before.
    /// - Returns: The new one, with axes as long as they were.
    private func turned(_ old: MapValveProjection) -> MapValveProjection {
        var new = old
        for (path, part) in [(\MapValveProjection.horizontal, 0), (\.vertical, 1)] {
            let axis = change.carried(old[keyPath: path])
            let scale = old.scale[part] == 0 ? 1 : old.scale[part]
            let stretch = axis.length > 0 ? old[keyPath: path].length / axis.length : 1
            new[keyPath: path] = (axis * stretch).tidied(parts: 1e9)
            new.scale[part] = Self.tidied(scale * stretch)
            let place = old[keyPath: path].dot(center) / scale + old.shift[part]
            new.shift[part] = Self.tidied(place - new[keyPath: path].dot(change(center)) / new.scale[part])
        }
        return new
    }

    /// Works out a brush primitive's matrix.
    ///
    /// - Parameter rows: The sums it must give.
    /// - Returns: The matrix.
    private func matrix(_ rows: [SIMD4<Double>]) -> MapTextureMatrix {
        let (across, down) = TexturePlacement.primitiveAxes(normal: after.normal)
        let new = rows.map { row in
            let factors = SIMD3(row.x, row.y, row.z)
            let line = SIMD2(Self.tidied(factors.dot(across), 1e12), Self.tidied(factors.dot(down), 1e12))
            // What the row counts along the normal is the same all over the wall.
            let middle = change(center)
            let place = factors.dot(middle) + row.w
            return SIMD3(line, Self.tidied(place - line.x * across.dot(middle) - line.y * down.dot(middle)))
        }
        return MapTextureMatrix(s: new[0], t: new[1])
    }

    /// Changes only the shift, for a wall that moved.
    ///
    /// - Parameter old: The placement before.
    /// - Returns: The new one.
    private func moved(_ old: MapTextureProjection) -> MapFaceProjection {
        let rows = TexturePlacement(.standard(old), on: before, dialect: dialect)
        var new = old
        let slide = [rows.horizontal, rows.vertical].map { SIMD3($0.x, $0.y, $0.z).dot(change.offset) }
        let read = SIMD2(rows.horizontal.w, rows.vertical.w)
        new.shift = shift(read - SIMD2(slide[0], slide[1]), keeping: old)
        return .standard(new)
    }

    /// Finds the closest placement of the oldest format.
    ///
    /// - Parameters:
    ///   - old: The placement before.
    ///   - rows: The sums it should give.
    /// - Returns: The new one.
    private func fitted(_ old: MapTextureProjection, to rows: [SIMD4<Double>]) -> MapFaceProjection {
        let depth = after.textureAxis
        let (first, second) = (depth == 0 ? 1 : 0, depth == 2 ? 1 : 2)
        // The format counts along two of the map's axes. On the wall the third follows from them.
        let normal = after.normal
        let lines = rows.map { row in
            SIMD2(
                row[first] - row[depth] * normal[first] / normal[depth],
                row[second] - row[depth] * normal[second] / normal[depth])
        }
        let oldScale = old.scale.replacing(with: 1, where: old.scale .== 0)
        let rotation = rotation(of: lines, near: old.rotation, scale: oldScale)
        let directions = Self.directions(rotation)
        var new = MapTextureProjection(shift: .zero, rotation: rotation, scale: oldScale)
        let middle = change(center)
        for part in 0..<2 {
            let size = (lines[part] * directions[part]).sum()
            if abs(size) > 1e-9 { new.scale[part] = Self.tidied(1 / size) }
            let place = (rows[part] * SIMD4(middle, 1)).sum()
            let line = directions[part] / new.scale[part]
            new.shift[part] = place - line.x * middle[first] - line.y * middle[second]
        }
        new.shift = shift(new.shift, keeping: old)
        return .standard(new)
    }

    /// Finds the rotation whose rows and columns run closest to two lines.
    ///
    /// The error is the sum of the squares of what each line has at right angles to its direction, which one rotation
    /// makes the smallest. Half a turn more is as good, with both scales negated.
    ///
    /// - Parameters:
    ///   - lines: The columns' line and the rows'.
    ///   - old: The rotation before.
    ///   - scale: The scale before, whose signs are kept where they can be.
    /// - Returns: The rotation, from 0 up to 360 degrees.
    private func rotation(of lines: [SIMD2<Double>], near old: Double, scale: SIMD2<Double>) -> Double {
        let (columns, rows) = (lines[0], lines[1])
        let sine = 2 * (columns.x * columns.y - rows.x * rows.y)
        let cosine = (columns.x * columns.x - columns.y * columns.y) - (rows.x * rows.x - rows.y * rows.y)
        let size = (columns * columns).sum() + (rows * rows).sum()
        guard (sine * sine + cosine * cosine).squareRoot() > size * 1e-9 else { return old }
        let half = atan2(sine, cosine) / 2 * 180 / .pi
        let choices = [half, half + 180].map { angle in
            var angle = Self.tidied(angle < 0 ? angle + 360 : angle)
            if dialect.hasWholeRotation { angle.round() }
            return angle >= 360 ? angle - 360 : angle
        }
        let ranks = choices.map { angle in
            let directions = Self.directions(angle)
            let kept = (0..<2).filter { (lines[$0] * directions[$0]).sum() * scale[$0] > 0 }.count
            let turn = abs((angle - old).remainder(dividingBy: 360))
            return Double(kept) * 1000 - turn
        }
        return ranks[0] >= ranks[1] ? choices[0] : choices[1]
    }

    /// Returns the directions of the columns and the rows on the two axes the oldest format counts along.
    ///
    /// - Parameter rotation: The rotation in degrees.
    /// - Returns: Both directions, one unit long.
    private static func directions(_ rotation: Double) -> [SIMD2<Double>] {
        let (sine, cosine) = TexturePlacement.sineAndCosine(degrees: rotation)
        return [SIMD2(cosine, sine), SIMD2(sine, -cosine)]
    }

    /// Returns a shift as the file should have it.
    ///
    /// - Parameters:
    ///   - new: The shift worked out.
    ///   - old: The placement before.
    /// - Returns: The shift, whole where the game reads whole ones. A part that says the same as before keeps the
    ///   file's number.
    private func shift(_ new: SIMD2<Double>, keeping old: MapTextureProjection) -> SIMD2<Double> {
        var result = SIMD2(Self.tidied(new.x), Self.tidied(new.y))
        if dialect.hasWholeShifts { result = result.rounded(.toNearestOrAwayFromZero) + 0 }
        let read = dialect.hasWholeShifts ? old.shift.rounded(.towardZero) : old.shift
        return result.replacing(with: old.shift, where: result .== read)
    }

    /// Returns a number without the noise of the sums it came from.
    ///
    /// - Parameters:
    ///   - number: The number.
    ///   - parts: How many parts of 1 are kept.
    /// - Returns: The nearest such number.
    private static func tidied(_ number: Double, _ parts: Double = 1e9) -> Double {
        (number * parts).rounded() / parts + 0
    }
}
