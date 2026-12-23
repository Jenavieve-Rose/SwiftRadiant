// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/fakkcompat/fc_tiki.cpp` `Channel`, `SkeletalTag`, `TanTag`,
// `Tag_Orientation`, `Tag_OrientationEx` and `Tag_NamedOrientation`
import RadiantFoundation

/// One channel of a pose as the game names it: an animation at a frame, perhaps cross-blending out of another
/// (the arguments of `Tag_OrientationEx`).
public struct TikiChannelFrame: Equatable, Sendable {
    /// The animation's number.
    public var animation: Int

    /// The frame.
    public var frame: Int

    /// The number of the animation being blended out of.
    public var crossBlendAnimation: Int

    /// That animation's frame.
    public var crossBlendFrame: Int

    /// How far the cross-blend has gone: from 0 (all the old animation) to 1 (none of it). 1 or more, or less
    /// than 0, is no cross-blend.
    public var crossBlendLerp: Float

    /// Creates a channel.
    ///
    /// - Parameters:
    ///   - animation: The animation's number.
    ///   - frame: The frame.
    ///   - crossBlendAnimation: The animation being blended out of.
    ///   - crossBlendFrame: That animation's frame.
    ///   - crossBlendLerp: How far the cross-blend has gone; 1 for none.
    public init(
        animation: Int, frame: Int, crossBlendAnimation: Int = -1, crossBlendFrame: Int = 0,
        crossBlendLerp: Float = 1
    ) {
        self.animation = animation
        self.frame = frame
        self.crossBlendAnimation = crossBlendAnimation
        self.crossBlendFrame = crossBlendFrame
        self.crossBlendLerp = crossBlendLerp
    }
}

/// The legs and torso channels the game asks a tag in (`Tag_OrientationEx`).
///
/// The legs channel poses the leg bones, or every bone without a torso channel; the torso channel the rest. A
/// torso channel alone poses every bone.
public struct TikiFramePose: Equatable, Sendable {
    /// The legs channel; also the animation and frame a vertex-animated model's tag is read at.
    public var legs: TikiChannelFrame

    /// The torso channel.
    public var torso: TikiChannelFrame

    /// Whether the legs channel is used when the torso's is.
    public var useLegs: Bool

    /// Whether the torso channel is used.
    public var useTorso: Bool

    /// Creates a pose.
    ///
    /// - Parameters:
    ///   - legs: The legs channel.
    ///   - torso: The torso channel.
    ///   - useLegs: Whether the legs channel is used with the torso's.
    ///   - useTorso: Whether the torso channel is used.
    public init(legs: TikiChannelFrame, torso: TikiChannelFrame, useLegs: Bool, useTorso: Bool) {
        self.legs = legs
        self.torso = torso
        self.useLegs = useLegs
        self.useTorso = useTorso
    }
}

extension TikiModel {
    /// Returns a tag's placement in an animation's frame, scaled (`Tag_Orientation`).
    ///
    /// - Parameters:
    ///   - tag: The tag's number.
    ///   - index: The animation's number.
    ///   - frame: The frame, clamped to the animation's.
    ///   - entityScale: The entity's scale, applied with the `.tik` scale to the origin.
    ///   - controllers: The entity's bone controllers; those on bones the skeleton lacks are ignored.
    /// - Returns: The placement, or the identity when the model, animation or tag doesn't have it.
    public func tagOrientation(
        _ tag: Int, animation index: Int, frame: Int, scale entityScale: Float = 1,
        controllers: [BoneController] = []
    ) -> TagOrientation {
        guard isSkeletal else { return vertexTag(tag, animation: index, frame: frame, scale: entityScale) }
        let legs = channel(TikiChannelFrame(animation: index, frame: frame))
        return skeletalTag(tag, legs: legs, torso: nil, scale: entityScale, controllers: controllers)
    }

    /// Returns a tag's placement in a pose of legs and torso with cross-blends, scaled (`Tag_OrientationEx`).
    ///
    /// - Parameters:
    ///   - tag: The tag's number.
    ///   - pose: The channels.
    ///   - entityScale: The entity's scale, applied with the `.tik` scale to the origin.
    ///   - controllers: The entity's bone controllers.
    /// - Returns: The placement, or the identity when the model, animations or tag don't have it.
    public func tagOrientation(
        _ tag: Int, pose: TikiFramePose, scale entityScale: Float = 1, controllers: [BoneController] = []
    ) -> TagOrientation {
        guard isSkeletal else {
            return vertexTag(tag, animation: pose.legs.animation, frame: pose.legs.frame, scale: entityScale)
        }
        var legs = pose.useLegs || !pose.useTorso ? channel(pose.legs) : nil
        var torso = pose.useTorso ? channel(pose.torso) : nil
        if legs == nil, pose.useTorso {
            (legs, torso) = (torso, nil)  // torso only: it drives every bone
        }
        return skeletalTag(tag, legs: legs, torso: torso, scale: entityScale, controllers: controllers)
    }

    /// Returns a tag's placement by name (`Tag_NamedOrientation`).
    ///
    /// - Parameters:
    ///   - name: The tag's name, in any case.
    ///   - index: The animation's number.
    ///   - frame: The frame.
    ///   - entityScale: The entity's scale.
    ///   - controllers: The entity's bone controllers.
    /// - Returns: The placement, or the identity when no tag has the name.
    public func tagOrientation(
        named name: String, animation index: Int, frame: Int, scale entityScale: Float = 1,
        controllers: [BoneController] = []
    ) -> TagOrientation {
        guard let tag = tagIndex(named: name) else { return .identity }
        return tagOrientation(tag, animation: index, frame: frame, scale: entityScale, controllers: controllers)
    }

    /// Returns a channel sampled at the start of its frames, so each frame's own key shows (`Channel`).
    ///
    /// - Parameter frames: The animations and frames.
    /// - Returns: The channel, or `nil` when its animation isn't a skeletal one of this model.
    func channel(_ frames: TikiChannelFrame) -> AnimationChannel? {
        guard let to = sample(frames.animation, frame: frames.frame) else { return nil }
        // a lerp below 0 is the client game's "no cross-blend" (cg_modelanim.c)
        let lerp = frames.crossBlendLerp
        if lerp >= 0, lerp < 1, let from = sample(frames.crossBlendAnimation, frame: frames.crossBlendFrame) {
            return AnimationChannel(to: to, from: from, blend: lerp)
        }
        return AnimationChannel(to: to)
    }

    /// Returns the sample at the start of an animation's frame.
    ///
    /// - Returns: The sample, or `nil` when the animation isn't a skeletal one of this model.
    private func sample(_ index: Int, frame: Int) -> AnimationSample? {
        guard case .skeletal(let animation)? = animation(index)?.frames else { return nil }
        return .atFrame(frame, of: animation)
    }

    /// Returns a skeletal tag in a pose, scaled (`SkeletalTag`).
    ///
    /// - Parameters:
    ///   - tag: The bone's number.
    ///   - legs: The legs channel; without one the answer is the identity.
    ///   - torso: The torso channel, or `nil`.
    ///   - entityScale: The entity's scale.
    ///   - controllers: The bone controllers; those on bones out of range are ignored.
    /// - Returns: The placement.
    func skeletalTag(
        _ tag: Int, legs: AnimationChannel?, torso: AnimationChannel?, scale entityScale: Float,
        controllers: [BoneController]
    ) -> TagOrientation {
        guard let skeleton, let legs,
            let local = try? skeleton.localPose(for: PoseInput(legs: legs, torso: torso))
        else { return .identity }
        let used = controllers.filter { local.indices.contains($0.bone) }
        let pose = skeleton.composed(local, controllers: used)
        guard pose.bones.indices.contains(tag) else { return .identity }
        return pose.bones[tag].scaled(by: entityScale * scale)
    }

    /// Returns a vertex-animated model's tag in a frame, scaled (`TanTag`).
    ///
    /// - Parameters:
    ///   - tag: The tag's number.
    ///   - index: The animation's number.
    ///   - frame: The frame, clamped to the tag's.
    ///   - entityScale: The entity's scale.
    /// - Returns: The placement, or the identity when the animation or tag doesn't have it.
    func vertexTag(_ tag: Int, animation index: Int, frame: Int, scale entityScale: Float) -> TagOrientation {
        guard case .vertex(let model)? = animation(index)?.frames, let placed = model.tag(tag, frame: frame) else {
            return .identity
        }
        return placed.scaled(by: entityScale * scale)
    }
}
