// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Face_FitTexture, id's q3radiant/Brush.cpp; Select_ShiftTexture, Select_ScaleTexture and
// Select_RotateTexture, id's q3radiant/SELECT.CPP; TexMatToFakeTexCoords, id's q3radiant/brush_primit.cpp;
// Patch_FitTexturing, id's q3radiant/PMESH.CPP
import Foundation
public import RadiantMap

/// One of the numbers that say how a texture lies on a wall.
///
/// They mean the same in every format of a map file.
public enum TextureNumber: CaseIterable, Hashable, Sendable {
    /// How far the picture is moved across, in its own pixels.
    case shiftX

    /// How far the picture is moved down, in its own pixels.
    case shiftY

    /// The map's units for each pixel across.
    case scaleX

    /// The map's units for each pixel down.
    case scaleY

    /// The angle in degrees.
    case angle

    /// Whether the number is about the picture's columns, 0, or its rows, 1.
    var part: Int { self == .shiftY || self == .scaleY ? 1 : 0 }
}

/// The part of a wall that a picture is moved to.
public enum TextureEdge: CaseIterable, Hashable, Sendable {
    /// The edge where the picture's left side goes.
    case left

    /// The edge where its right side goes.
    case right

    /// The edge where its top goes.
    case top

    /// The edge where its bottom goes.
    case bottom

    /// The wall's middle, where the picture's middle goes.
    case center
}

extension MapFaceProjection {
    /// Returns the plain placement of a texture: without a shift or an angle.
    ///
    /// - Parameters:
    ///   - format: The map's format.
    ///   - plane: The wall's plane.
    ///   - scale: The units for each pixel across and down.
    ///   - size: The picture's width and height in pixels.
    /// - Returns: The placement.
    public static func unturned(
        in format: MapFormat, facing plane: FacePlane, scale: SIMD2<Double>, pictureSize size: SIMD2<Double>
    ) -> MapFaceProjection {
        let model: MapFaceProjection =
            switch format {
            case .standard: .standard(MapTextureProjection(shift: .zero, rotation: 0, scale: scale))
            case .valve:
                .valve(
                    MapValveProjection(horizontal: .zero, vertical: .zero, shift: .zero, rotation: 0, scale: scale))
            case .brushPrimitives:
                .primitive(MapTextureMatrix(s: [1 / (size.x * scale.x), 0, 0], t: [0, 1 / (size.y * scale.y), 0]))
            }
        return plain(like: model, facing: plane)
    }

    /// Returns one of the placement's numbers.
    ///
    /// - Parameters:
    ///   - number: The number.
    ///   - size: The picture's width and height in pixels, which a brush primitive counts in.
    /// - Returns: The number.
    public func value(of number: TextureNumber, pictureSize size: SIMD2<Double>) -> Double {
        switch self {
        case .standard(let old): return old.numbers.value(of: number)
        case .valve(let old): return old.numbers.value(of: number)
        case .primitive(let matrix):
            let rows = [matrix.s * size.x, matrix.t * size.y]
            let row = rows[number.part]
            let length = (row.x * row.x + row.y * row.y).squareRoot()
            switch number {
            case .shiftX, .shiftY: return row.z.tidied
            case .scaleX: return length == 0 ? 1 : (1 / length).tidied
            case .scaleY:
                // A mirrored picture has its rows the other way around.
                let turn = rows[0].x * rows[1].y - rows[0].y * rows[1].x
                return length == 0 ? 1 : ((turn < 0 ? -1 : 1) / length).tidied
            case .angle:
                let angle = (atan2(-row.y, row.x) * 180 / .pi).tidied
                return angle < 0 ? angle + 360 : angle
            }
        }
    }

    /// Returns the placement with one number changed.
    ///
    /// - Parameters:
    ///   - number: The number.
    ///   - value: Its new value, which is rounded for a game that reads only whole ones.
    ///   - size: The picture's width and height in pixels.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The new placement, or `nil` for a scale of 0 and for what isn't a number.
    public func setting(
        _ number: TextureNumber, to value: Double, pictureSize size: SIMD2<Double>, dialect: MapDialect
    ) -> MapFaceProjection? {
        let isScale = number == .scaleX || number == .scaleY
        guard value.isFinite, !isScale || value != 0 else { return nil }
        switch self {
        case .standard(var new):
            var value = value
            let isWhole = number == .angle ? dialect.hasWholeRotation : !isScale && dialect.hasWholeShifts
            if isWhole { value.round() }
            new.numbers.set(number, to: value)
            return .standard(new)
        case .valve(var new):
            if number == .angle, let axis = new.vertical.cross(new.horizontal).unit {
                new.horizontal = new.horizontal.turned(around: axis, degrees: value - new.rotation)
                new.vertical = new.vertical.turned(around: axis, degrees: value - new.rotation)
            }
            new.numbers.set(number, to: value)
            return .valve(new)
        case .primitive(var matrix):
            let old = self.value(of: number, pictureSize: size)
            let path = number.part == 0 ? \MapTextureMatrix.s : \.t
            switch number {
            case .shiftX, .shiftY: matrix[keyPath: path].z = value / size[number.part]
            case .scaleX, .scaleY:
                matrix[keyPath: path].x *= old / value
                matrix[keyPath: path].y *= old / value
            case .angle:
                let (sine, cosine) = TexturePlacement.sineAndCosine(degrees: (value - old).wholeTurn)
                for (path, side) in [(\MapTextureMatrix.s, size.x), (\.t, size.y)] {
                    let row = matrix[keyPath: path] * side
                    matrix[keyPath: path].x = (cosine * row.x + sine * row.y) / side
                    matrix[keyPath: path].y = (cosine * row.y - sine * row.x) / side
                }
            }
            return .primitive(matrix)
        }
    }
}

/// The numbers that the two older formats write as they are.
private struct PlainNumbers {
    /// The shift, in pixels.
    var shift: SIMD2<Double>

    /// The angle in degrees.
    var rotation: Double

    /// The units for each pixel.
    var scale: SIMD2<Double>

    /// Returns one of the numbers.
    ///
    /// - Parameter number: Which one.
    /// - Returns: The number, with 1 for a scale of 0, as the compilers read it.
    func value(of number: TextureNumber) -> Double {
        switch number {
        case .shiftX, .shiftY: shift[number.part]
        case .scaleX, .scaleY: scale[number.part] == 0 ? 1 : scale[number.part]
        case .angle: rotation
        }
    }

    /// Changes one of the numbers.
    ///
    /// - Parameters:
    ///   - number: Which one.
    ///   - value: Its new value.
    mutating func set(_ number: TextureNumber, to value: Double) {
        switch number {
        case .shiftX, .shiftY: shift[number.part] = value
        case .scaleX, .scaleY: scale[number.part] = value
        case .angle: rotation = value
        }
    }
}

extension MapTextureProjection {
    /// The numbers.
    fileprivate var numbers: PlainNumbers {
        get { PlainNumbers(shift: shift, rotation: rotation, scale: scale) }
        set { (shift, rotation, scale) = (newValue.shift, newValue.rotation, newValue.scale) }
    }
}

extension MapValveProjection {
    /// The numbers.
    fileprivate var numbers: PlainNumbers {
        get { PlainNumbers(shift: shift, rotation: rotation, scale: scale) }
        set { (shift, rotation, scale) = (newValue.shift, newValue.rotation, newValue.scale) }
    }
}

extension SIMD3<Double> {
    /// Returns the direction turned around another.
    ///
    /// - Parameters:
    ///   - axis: The direction to turn around, one unit long.
    ///   - degrees: How far.
    /// - Returns: The new direction.
    fileprivate func turned(around axis: Self, degrees: Double) -> Self {
        let (sine, cosine) = TexturePlacement.sineAndCosine(degrees: degrees.wholeTurn)
        return (self * cosine + axis.cross(self) * sine + axis * (axis.dot(self) * (1 - cosine))).tidied(parts: 1e9)
    }
}

extension Double {
    /// The angle in degrees, from 0 up to 360.
    fileprivate var wholeTurn: Double {
        let rest = truncatingRemainder(dividingBy: 360)
        return rest < 0 ? rest + 360 : rest
    }

    /// The number without the noise of the sums it came from.
    var tidied: Double { (self * 1e9).rounded() / 1e9 + 0 }
}
