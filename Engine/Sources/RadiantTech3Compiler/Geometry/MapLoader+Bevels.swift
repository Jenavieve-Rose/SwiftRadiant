// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: AddBrushBevels, TextureAxisFromPlane and QuakeTextureVecs, id's q3map/map.c

import Foundation
import RadiantMap

extension MapLoader {
    /// Puts the six axial sides first in a fixed order, adding any missing (`AddBrushBevels`).
    ///
    /// Ritual's compiler adds no edge bevels: no brush of `swamp1.bsp` has one, so that half of id's function
    /// is left out. A new side takes the shader of the brush's first side at that moment, where id's has none:
    /// `homes2evil.bsp` brush 1286 has `genmetal_3`, its first side's, on both bevels.
    ///
    /// - Parameter brush: The brush.
    mutating func addBevels(_ brush: inout Brush) {
        var order = 0
        for axis in 0..<3 {
            for direction: Float in [-1, 1] {
                var index = brush.sides.firstIndex { planes[$0.plane].normal[axis] == direction } ?? brush.sides.count
                if index == brush.sides.count {
                    var normal = Vec3.zero
                    normal[axis] = direction
                    let distance = direction == 1 ? brush.bounds.maxs[axis] : -brush.bounds.mins[axis]
                    let shader = brush.sides.first?.shader
                    var side = BrushSide(plane: planes.find(normal: normal, distance: distance), shader: shader)
                    side.isBevel = true
                    brush.sides.append(side)
                    index = brush.sides.count - 1
                }
                if index != order { brush.sides.swapAt(order, index) }
                order += 1
            }
        }
    }

    /// The texture axes for each of the six directions a plane can face most (`baseaxis`).
    private static let baseAxes: [(Vec3, Vec3, Vec3)] = [
        (Vec3(0, 0, 1), Vec3(1, 0, 0), Vec3(0, -1, 0)), (Vec3(0, 0, -1), Vec3(1, 0, 0), Vec3(0, -1, 0)),
        (Vec3(1, 0, 0), Vec3(0, 1, 0), Vec3(0, 0, -1)), (Vec3(-1, 0, 0), Vec3(0, 1, 0), Vec3(0, 0, -1)),
        (Vec3(0, 1, 0), Vec3(1, 0, 0), Vec3(0, 0, -1)), (Vec3(0, -1, 0), Vec3(1, 0, 0), Vec3(0, 0, -1)),
    ]

    /// The world-to-texture vectors of an old-format side (`QuakeTextureVecs`).
    ///
    /// Ritual's editor writes the rotation with two decimals, which is read whole here, where id's reads it
    /// with `atoi`.
    ///
    /// - Parameters:
    ///   - plane: The side's plane.
    ///   - projection: The shift, rotation and scale.
    /// - Returns: The `s` and `t` vectors, the shift in the fourth component.
    static func textureVectors(
        plane: GeometryPlane, projection: MapTextureProjection
    ) -> (SIMD4<Float>, SIMD4<Float>) {
        var best: Float = 0
        var bestAxis = 0
        for (index, axes) in baseAxes.enumerated() {
            let dot = GeometryMath.dot(plane.normal, axes.0)
            if dot > best {
                best = dot
                bestAxis = index
            }
        }
        var vecs = [baseAxes[bestAxis].1, baseAxes[bestAxis].2]
        let scale = SIMD2(
            projection.scale.x == 0 ? 1 : Float(projection.scale.x),
            projection.scale.y == 0 ? 1 : Float(projection.scale.y))
        let rotate = Float(projection.rotation)
        let (sine, cosine) = sineAndCosine(degrees: rotate)
        let sv = vecs[0].x != 0 ? 0 : (vecs[0].y != 0 ? 1 : 2)
        let tv = vecs[1].x != 0 ? 0 : (vecs[1].y != 0 ? 1 : 2)
        for index in 0..<2 {
            let ns = cosine * vecs[index][sv] - sine * vecs[index][tv]
            let nt = sine * vecs[index][sv] + cosine * vecs[index][tv]
            vecs[index][sv] = ns
            vecs[index][tv] = nt
        }
        let shift = SIMD2(Float(Int(projection.shift.x)), Float(Int(projection.shift.y)))
        return (
            SIMD4(vecs[0] / scale.x, shift.x), SIMD4(vecs[1] / scale.y, shift.y)
        )
    }

    /// The sine and cosine of a rotation, exact for the right angles.
    ///
    /// Ritual's compiler multiplies by 1/180 rounded to `float`, takes the sine of the angle unrounded and the
    /// cosine of it stored as `float` (`ang`). Seen in its output: 140 rotations of test cubes compiled with it,
    /// and every rotated face of the retail oracle maps.
    ///
    /// - Parameter degrees: The rotation.
    /// - Returns: The sine and cosine.
    static func sineAndCosine(degrees: Float) -> (Float, Float) {
        switch degrees {
        case 0: return (0, 1)
        case 90: return (1, 0)
        case 180: return (0, -1)
        case 270: return (-1, 0)
        default:
            let angle = Double(degrees) * Double(Float(1.0 / 180)) * Double.pi
            return (Float(sin(angle)), Float(cos(Double(Float(angle)))))
        }
    }
}
