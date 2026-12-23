// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: InsertMD3Model, id's q3map/misc_model.c, and AngleVectors, id's code/game/q_math.c, as Ritual's compiler
// bakes a TIKI model
import RadiantFoundation
import RadiantModels

/// Where a baked static model goes: the entity's origin, the axes its angles give and the model's scale.
///
/// Ritual's compiler works each coordinate as below; every vertex position and normal of the 387 baked models
/// of `homes2evil.bsp` and `swamp1.bsp` comes out to the bit, and so do hand-made maps built with its compiler
/// to try one key at a time (an `angles` key, scales, a `.tik` `origin`). The model's frame scale and offset
/// are scaled in `float` by the `.tik` file's scale times the entity's, the `.tik` file's origin added to the
/// offset first; a coordinate is the packed value times its scale plus its offset, rounded once to `float`.
/// The model is then turned by the forward, left and up vectors of the entity's `angles`, or of a yaw of its
/// `angle` when it has none, each sum of three products rounded once, and moved to the origin.
struct StaticModelPlacement: Sendable {
    /// The entity's origin.
    var origin: Vec3

    /// The forward, left and up vectors the model's x, y and z axes are turned to.
    var axes: [Vec3]

    /// The `.tik` file's scale times the entity's, in `float`.
    var scale: Float

    /// Places a model.
    ///
    /// - Parameters:
    ///   - origin: The entity's origin.
    ///   - angles: Pitch, yaw and roll in degrees.
    ///   - scale: The `.tik` file's scale times the entity's.
    init(origin: Vec3, angles: Vec3, scale: Float) {
        self.origin = origin
        self.scale = scale
        axes = Self.axes(angles)
    }

    /// The forward, left and up vectors of pitch, yaw and roll (`AngleVectors`, the right vector negated).
    ///
    /// - Parameter angles: Pitch, yaw and roll in degrees.
    /// - Returns: The three vectors.
    static func axes(_ angles: Vec3) -> [Vec3] {
        func sineAndCosine(_ degrees: Float) -> (Double, Double) {
            let radians = Double(Float(Double(degrees) / 180 * Double.pi))
            return (Double(Float(X87Trig.sin(radians))), Double(Float(X87Trig.cos(radians))))
        }
        let (sp, cp) = sineAndCosine(angles.x)
        let (sy, cy) = sineAndCosine(angles.y)
        let (sr, cr) = sineAndCosine(angles.z)
        let forward = Vec3(Float(cp * cy), Float(cp * sy), Float(-sp))
        let right = Vec3(
            Float(-sr * sp * cy + -cr * -sy), Float(-sr * sp * sy + -cr * cy), Float(-sr * cp))
        let up = Vec3(Float(cr * sp * cy + -sr * -sy), Float(cr * sp * sy + -sr * cy), Float(cr * cp))
        return [forward, -right, up]
    }

    /// A model-space point or direction turned by the axes, each coordinate summed in `double` and rounded once.
    ///
    /// - Parameter vector: The vector in the model's space.
    /// - Returns: The turned vector.
    func turned(_ vector: Vec3) -> Vec3 {
        var result = Vec3.zero
        for axis in 0..<3 {
            result[axis] = Float(
                Double(vector.x) * Double(axes[0][axis]) + Double(vector.y) * Double(axes[1][axis])
                    + Double(vector.z) * Double(axes[2][axis]))
        }
        return result
    }

    /// The vertices of one frame of a TIKI mesh surface, placed in the world.
    ///
    /// - Parameters:
    ///   - surface: The surface.
    ///   - frame: The frame's scale and offset.
    ///   - modelOrigin: The `.tik` file's `origin`.
    /// - Returns: The vertices, white, with the mesh's texture coordinates.
    func vertices(of surface: TANSurface, frame: TANFrame, modelOrigin: Vector3) -> [DrawVertex] {
        let frameScale = frame.scale * scale
        let frameOffset = (frame.offset + modelOrigin) * scale
        return (0..<surface.vertexCount).map { index in
            var vertex = DrawVertex()
            var model = Vec3.zero
            for axis in 0..<3 {
                let packed = Double(surface.packedPositions[index * 3 + axis])
                model[axis] = Float(packed * Double(frameScale[axis]) + Double(frameOffset[axis]))
            }
            vertex.xyz = origin + turned(model)
            vertex.normal = turned(Self.normal(packed: surface.packedNormals[index]))
            vertex.st = surface.textureCoordinates[index]
            return vertex
        }
    }

    /// A normal decoded from its latitude and longitude bytes as `InsertMD3Model` does, by steps of π/128.
    ///
    /// The engine reads the same bytes by steps of 2π/255 (``TANModel/decodedNormal(_:)``); the compiler's
    /// own decoding is what Ritual's files hold.
    ///
    /// - Parameter packed: The packed normal: latitude in the high byte, longitude in the low.
    /// - Returns: The unit normal in the model's space.
    static func normal(packed: Int16) -> Vec3 {
        let bits = UInt16(bitPattern: packed)
        let latitude = Double((bits >> 8) & 0xFF) * (Double.pi / 128)
        let longitude = Double(bits & 0xFF) * (Double.pi / 128)
        let sinLongitude = X87Trig.sin(longitude)
        return Vec3(
            Float(X87Trig.cos(latitude) * sinLongitude), Float(X87Trig.sin(latitude) * sinLongitude),
            Float(X87Trig.cos(Double(Float(longitude)))))
    }
}
