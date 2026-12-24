// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
public import RadiantMap

/// A change to where a wall or a curve lies on its picture, as the UV editor makes it.
///
/// Places are counted in pictures: 1 is a whole one, across or down. The change says where a place of the wall goes, and
/// ``MapFaceProjection/changed(by:on:pictureSize:dialect:)`` finds the numbers that put it there.
///
/// ```swift
/// face.projection = face.projection.changed(
///     by: .shift([0.25, 0]), on: wall, pictureSize: size, dialect: dialect)
/// ```
public enum TextureChange: Equatable, Sendable {
    /// Moves it across and down.
    case shift(SIMD2<Double>)

    /// Makes it larger or smaller across and down, around a place that stays.
    ///
    /// A negative number turns it over.
    case scale(SIMD2<Double>, about: SIMD2<Double>)

    /// Turns it by an angle in degrees, clockwise as the picture is seen, around a place that stays.
    case turn(Double, about: SIMD2<Double>)

    /// Whether nothing changes.
    public var isNothing: Bool {
        switch self {
        case .shift(let offset): offset == .zero
        case .scale(let factors, _): factors == .one
        case .turn(let degrees, _): degrees == 0
        }
    }

    /// Returns where a place goes.
    ///
    /// - Parameters:
    ///   - place: The place, in pictures.
    ///   - unit: The size of a picture where it is turned: on a wall in the map's units, negative where it is mirrored,
    ///     and for a curve in pixels. Without it a turn on a picture that isn't square would bend its corners.
    /// - Returns: The new place.
    public func place(of place: SIMD2<Double>, unit: SIMD2<Double>) -> SIMD2<Double> {
        switch self {
        case .shift(let offset): return place + offset
        case .scale(let factors, let center): return center + (place - center) * factors
        case .turn(let degrees, let center):
            let rest = degrees.truncatingRemainder(dividingBy: 360)
            let (sine, cosine) = TexturePlacement.sineAndCosine(degrees: rest < 0 ? rest + 360 : rest)
            let way = (place - center) * unit
            return center + SIMD2(way.x * cosine - way.y * sine, way.x * sine + way.y * cosine) / unit
        }
    }
}

extension MapFaceProjection {
    /// Returns the size of the picture on a wall, in the map's units, negative where it is mirrored.
    ///
    /// - Parameter size: The picture's width and height in pixels.
    /// - Returns: The width and the height.
    public func unit(pictureSize size: SIMD2<Double>) -> SIMD2<Double> {
        size * SIMD2(value(of: .scaleX, pictureSize: size), value(of: .scaleY, pictureSize: size))
    }

    /// Returns the placement that puts each place of a wall where a change says.
    ///
    /// Every format can hold every change. A game that reads whole shifts and angles gets the nearest.
    ///
    /// - Parameters:
    ///   - change: The change.
    ///   - wall: The wall.
    ///   - size: The picture's width and height in pixels.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The new placement.
    public func changed(
        by change: TextureChange, on wall: BrushShape.Face, pictureSize size: SIMD2<Double>, dialect: MapDialect
    ) -> MapFaceProjection {
        guard !wall.corners.isEmpty, !change.isNothing else { return self }
        var (new, numbers): (MapFaceProjection, [(TextureNumber, Double)]) = (self, [])
        switch change {
        case .shift: break
        case .scale(let factors, _):
            guard factors.x != 0, factors.y != 0 else { return self }
            if case .primitive(var matrix) = self {
                // Which of its rows is mirrored can't be told from one alone, so they are changed together.
                matrix.s *= SIMD3(factors.x, factors.x, 1)
                matrix.t *= SIMD3(factors.y, factors.y, 1)
                new = .primitive(matrix)
                break
            }
            // Where the wall covers more of the picture, the picture is smaller on the wall.
            numbers = [
                (.scaleX, value(of: .scaleX, pictureSize: size) / factors.x),
                (.scaleY, value(of: .scaleY, pictureSize: size) / factors.y),
            ].filter { $0.1.isFinite }
        case .turn(let degrees, _):
            let angle = (value(of: .angle, pictureSize: size) + degrees).truncatingRemainder(dividingBy: 360)
            numbers = [(.angle, angle < 0 ? angle + 360 : angle)]
        }
        for (number, value) in numbers {
            new = new.setting(number, to: value.tidied, pictureSize: size, dialect: dialect) ?? new
        }
        // Then the shift that brings the wall's middle to its place.
        let middle = wall.corners.reduce(.zero, +) / Double(wall.corners.count)
        let old = TexturePlacement(self, on: wall.plane, dialect: dialect).coordinate(at: middle, pictureSize: size)
        let now = TexturePlacement(new, on: wall.plane, dialect: dialect).coordinate(at: middle, pictureSize: size)
        let gap = (change.place(of: old, unit: unit(pictureSize: size)) - now) * size
        for (number, part) in [(TextureNumber.shiftX, 0), (.shiftY, 1)] {
            let shift = (new.value(of: number, pictureSize: size) + gap[part]).tidied
            new = new.setting(number, to: shift, pictureSize: size, dialect: dialect) ?? new
        }
        return new
    }
}

extension MapPatch {
    /// Returns the curve with each point's place on the picture where a change says.
    ///
    /// - Parameters:
    ///   - change: The change.
    ///   - size: The picture's width and height in pixels.
    /// - Returns: The new curve, whose shape is the same.
    public func changed(by change: TextureChange, pictureSize size: SIMD2<Double>) -> MapPatch {
        var new = self
        for (column, points) in columns.enumerated() {
            for (row, point) in points.enumerated() {
                let place = change.place(of: point.textureCoordinate, unit: size)
                new.columns[column][row].textureCoordinate = SIMD2(place.x.tidied, place.y.tidied)
            }
        }
        return new
    }
}
