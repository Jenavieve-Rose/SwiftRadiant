// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `BoneController`, `ComposePose`, `EvaluateChannel`, `EvaluateLocalPose`, `EvaluatePose` and
// `SkinSurface` in the reference's `engine/formats/src/skeletal.cpp` and `skeletal.h`
import RadiantFoundation

/// A bone controller (`entityState_t` `bone_tag` and `bone_quat`): the game turns one bone by a rotation.
///
/// Heads, torsos and the actors' lip-sync mouths are turned this way. The rotation turns the bone's model-space
/// axes about its own origin once its parent is posed, and the bone's children follow.
public struct BoneController: Equatable, Sendable {
    /// The bone's index in the skeleton.
    public var bone: Int

    /// The rotation, as Ritual's `EulerToQuat` makes it.
    public var rotation: Quaternion

    /// Creates a controller from a rotation.
    ///
    /// - Parameters:
    ///   - bone: The bone's index.
    ///   - rotation: The rotation.
    public init(bone: Int, rotation: Quaternion) {
        self.bone = bone
        self.rotation = rotation
    }
}

/// A pose an animation can't give a skeleton.
public enum PoseError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The animation's bone count differs from the skeleton's.
    case boneCountMismatch(animation: String, animationBones: Int, modelBones: Int)

    /// The reason, as the reference's message words it.
    public var description: String {
        switch self {
        case .boneCountMismatch(let animation, let animationBones, let modelBones):
            "pose: animation \(animation) has \(animationBones) bones, the model \(modelBones)"
        }
    }
}

/// A skeleton posed in model space: one placement per bone.
///
/// ```swift
/// let pose = try model.pose(for: PoseInput(legs: AnimationChannel(to: AnimationSample(animation: idle, time: 0))))
/// let head = pose.bones[model.boneIndex(named: "Bip01 Head") ?? 0]
/// ```
public struct SkeletalPose: Equatable, Sendable {
    /// Each bone's origin and axes in model space, in the skeleton's order.
    public var bones: [TagOrientation]
}

extension SkeletalModel {
    /// Returns each bone's local pose for the legs, torso and cross-blends (`EvaluateLocalPose`), before
    /// ``composed(_:controllers:)``.
    ///
    /// - Parameter input: The channels.
    /// - Returns: One pose per bone, relative to its parent.
    /// - Throws: ``PoseError`` when an animation's bone count differs from the skeleton's.
    public func localPose(for input: PoseInput) throws(PoseError) -> [BonePose] {
        var local = try channelPose(input.legs)
        if let torsoChannel = input.torso {
            let torso = try channelPose(torsoChannel)
            for index in bones.indices where !bones[index].isLeg {
                local[index] = torso[index]
            }
        }
        return local
    }

    /// Returns the pose in model space for the legs, torso and cross-blends, with bone controllers
    /// (`EvaluatePose`).
    ///
    /// - Parameters:
    ///   - input: The channels.
    ///   - controllers: The bone controllers, applied in order.
    /// - Returns: The pose.
    /// - Throws: ``PoseError`` when an animation's bone count differs from the skeleton's.
    public func pose(for input: PoseInput, controllers: [BoneController] = []) throws(PoseError) -> SkeletalPose {
        composed(try localPose(for: input), controllers: controllers)
    }

    /// Places local poses in model space, root first (`ComposePose`).
    ///
    /// World axes are the local axes times the parent's, and the origin is the parent's plus the offset along the
    /// parent's axes. A controller turns its bone's axes, the axes times the controller's matrix, once the bone is
    /// placed; its children then follow. Several controllers on one bone apply in order.
    ///
    /// - Parameters:
    ///   - local: Each bone's pose relative to its parent; bones past its end stay at the identity.
    ///   - controllers: The bone controllers.
    /// - Returns: The pose.
    public func composed(_ local: [BonePose], controllers: [BoneController] = []) -> SkeletalPose {
        var placed = [TagOrientation](repeating: .identity, count: bones.count)
        for index in 0..<min(bones.count, local.count) {
            let axis = Axis(boneRotation: local[index].rotation)
            let offset = local[index].offset
            if let parentIndex = bones[index].parent {
                let parent = placed[parentIndex]
                let p = parent.axis
                let origin = Vector3(
                    parent.origin.x + offset.x * p.forward.x + offset.y * p.left.x + offset.z * p.up.x,
                    parent.origin.y + offset.x * p.forward.y + offset.y * p.left.y + offset.z * p.up.y,
                    parent.origin.z + offset.x * p.forward.z + offset.y * p.left.z + offset.z * p.up.z)
                placed[index] = TagOrientation(origin: origin, axis: axis.multiplied(by: p))
            } else {
                placed[index] = TagOrientation(origin: offset, axis: axis)
            }
            for controller in controllers where controller.bone == index {
                placed[index].axis = placed[index].axis.multiplied(by: Axis(boneRotation: controller.rotation))
            }
        }
        return SkeletalPose(bones: placed)
    }

    /// Returns the model-space position of each vertex of a surface in a pose (`SkinSurface`).
    ///
    /// - Parameters:
    ///   - surface: One of the model's surfaces.
    ///   - pose: A pose of this model.
    /// - Returns: One position per vertex.
    public func skinnedPositions(of surface: SkeletalSurface, in pose: SkeletalPose) -> [Vector3] {
        surface.vertices.map { vertex in
            var (x, y, z) = (Float(0), Float(0), Float(0))
            for weight in vertex.weights {
                let bone = pose.bones[weight.bone]
                let (o, a) = (weight.offset, bone.axis)
                x += weight.weight * (bone.origin.x + o.x * a.forward.x + o.y * a.left.x + o.z * a.up.x)
                y += weight.weight * (bone.origin.y + o.x * a.forward.y + o.y * a.left.y + o.z * a.up.y)
                z += weight.weight * (bone.origin.z + o.x * a.forward.z + o.y * a.left.z + o.z * a.up.z)
            }
            return Vector3(x, y, z)
        }
    }

    /// Returns one channel's local poses, cross-blended when it has a ``AnimationChannel/from`` below full blend
    /// (`EvaluateChannel`).
    ///
    /// - Parameter channel: The channel.
    /// - Returns: One pose per bone.
    /// - Throws: ``PoseError`` when either animation's bone count differs from the skeleton's.
    private func channelPose(_ channel: AnimationChannel) throws(PoseError) -> [BonePose] {
        for sample in [channel.to, channel.from].compactMap(\.self) where sample.animation.boneCount != bones.count {
            throw .boneCountMismatch(
                animation: sample.animation.name, animationBones: sample.animation.boneCount, modelBones: bones.count)
        }
        let poses = channel.to.bonePoses()
        guard let from = channel.from, channel.blend < 1 else { return poses }
        return BonePose.blended(from.bonePoses(), poses, fraction: channel.blend < 0 ? 0 : channel.blend)
    }
}
