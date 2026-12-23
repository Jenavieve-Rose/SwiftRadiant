// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: TextureAxisFromPlane and ParseBrush, id's qutils/QBSP/MAP.C; TexinfoForBrushTexture, id's
// bsp/qbsp3/textures.c; QuakeTextureVecs, id's q3map/map.c; ComputeAxisBase, id's q3map/brush_primit.c
import Foundation
public import RadiantMap

/// Where a texture lies on a face: two sums that turn a point of the map into a place on the picture.
public struct TexturePlacement: Equatable, Sendable {
    /// The sum for the picture's columns: a direction, and what to add.
    public let horizontal: SIMD4<Double>

    /// The sum for the picture's rows, which count downward.
    public let vertical: SIMD4<Double>

    /// A Boolean value that indicates whether the sums give texels.
    ///
    /// Otherwise they give parts of the picture, as id's brush primitives do.
    public let countsTexels: Bool

    /// Works out how a texture lies on a face.
    ///
    /// The fractions of a shift and a rotation are dropped for the games whose compiler drops them, so the face
    /// looks as it will in the game.
    ///
    /// - Parameters:
    ///   - projection: What the map says.
    ///   - plane: The face's plane.
    ///   - dialect: How the map's game reads the numbers.
    public init(_ projection: MapFaceProjection, on plane: FacePlane, dialect: MapDialect) {
        switch projection {
        case .standard(let standard):
            let axes = Self.standardAxes(standard, on: plane, dialect: dialect)
            horizontal = axes.horizontal
            vertical = axes.vertical
            countsTexels = true
        case .valve(let valve):
            let scale = Self.usable(valve.scale)
            horizontal = SIMD4(valve.horizontal / scale.x, valve.shift.x)
            vertical = SIMD4(valve.vertical / scale.y, valve.shift.y)
            countsTexels = true
        case .primitive(let matrix):
            let (across, down) = Self.primitiveAxes(normal: plane.normal)
            horizontal = SIMD4(across * matrix.s.x + down * matrix.s.y, matrix.s.z)
            vertical = SIMD4(across * matrix.t.x + down * matrix.t.y, matrix.t.z)
            countsTexels = false
        }
    }

    /// Works out a standard placement: along the axis the face looks at most, turned and scaled.
    ///
    /// - Parameters:
    ///   - projection: The shift, rotation and scale.
    ///   - plane: The face's plane.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The sums for the picture's columns and rows.
    private static func standardAxes(
        _ projection: MapTextureProjection, on plane: FacePlane, dialect: MapDialect
    ) -> (horizontal: SIMD4<Double>, vertical: SIMD4<Double>) {
        let axes = Self.axes[plane.textureAxis]
        let rotation = dialect.hasWholeRotation ? projection.rotation.rounded(.towardZero) : projection.rotation
        let (sine, cosine) = Self.sineAndCosine(degrees: rotation)
        // Both axes run along one of the map's, so turning them mixes only those two.
        let first = axes.horizontal.x != 0 ? 0 : 1
        let second = axes.vertical.y != 0 ? 1 : 2
        var lines = [axes.horizontal, axes.vertical]
        for index in lines.indices {
            let line = lines[index]
            lines[index][first] = cosine * line[first] - sine * line[second]
            lines[index][second] = sine * line[first] + cosine * line[second]
        }
        let scale = Self.usable(projection.scale)
        var shift = projection.shift
        if dialect.hasWholeShifts { shift.round(.towardZero) }
        return (SIMD4(lines[0] / scale.x, shift.x), SIMD4(lines[1] / scale.y, shift.y))
    }

    /// Returns the place on the picture that lies at a point: 0 to 1 across it, and more where it repeats.
    ///
    /// - Parameters:
    ///   - point: The point on the face.
    ///   - size: The picture's width and height in texels.
    /// - Returns: The place, across and down.
    public func coordinate(at point: MapPoint, pictureSize size: SIMD2<Double>) -> SIMD2<Double> {
        let place = SIMD4(point, 1)
        let sums = SIMD2((horizontal * place).sum(), (vertical * place).sum())
        return countsTexels ? sums / size : sums
    }

    /// Returns a scale with 1 for each 0, as the compilers read it.
    ///
    /// - Parameter scale: The scale in the map.
    /// - Returns: The scale to divide by.
    private static func usable(_ scale: SIMD2<Double>) -> SIMD2<Double> {
        scale.replacing(with: 1, where: scale .== 0)
    }

    /// The directions of a picture's columns and rows by the axis it is laid along (`baseaxis`).
    private static let axes: [(horizontal: SIMD3<Double>, vertical: SIMD3<Double>)] = [
        (SIMD3(0, 1, 0), SIMD3(0, 0, -1)), (SIMD3(1, 0, 0), SIMD3(0, 0, -1)), (SIMD3(1, 0, 0), SIMD3(0, -1, 0)),
    ]

    /// The two axes of a brush primitive's face (`ComputeAxisBase`).
    ///
    /// - Parameter normal: The direction the face looks in.
    /// - Returns: The directions the matrix's first two columns count along.
    static func primitiveAxes(normal: SIMD3<Double>) -> (across: SIMD3<Double>, down: SIMD3<Double>) {
        var clean = normal
        for axis in 0..<3 where abs(clean[axis]) < 1e-6 { clean[axis] = 0 }
        let flat = (clean.x * clean.x + clean.y * clean.y).squareRoot()
        // For a floor or ceiling id's arc tangent of 0 and 0 is 0, which is the direction of x.
        let (cosine, sine) = flat == 0 ? (1, 0) : (clean.x / flat, clean.y / flat)
        return (SIMD3(-sine, cosine, 0), SIMD3(clean.z * cosine, clean.z * sine, -flat))
    }

    /// The sine and cosine of a rotation, exact for the right angles.
    ///
    /// - Parameter degrees: The rotation.
    /// - Returns: The sine and cosine.
    static func sineAndCosine(degrees: Double) -> (sine: Double, cosine: Double) {
        switch degrees {
        case 0: return (0, 1)
        case 90: return (1, 0)
        case 180: return (0, -1)
        case 270: return (-1, 0)
        default:
            let angle = degrees / 180 * .pi
            return (sin(angle), cos(angle))
        }
    }
}
