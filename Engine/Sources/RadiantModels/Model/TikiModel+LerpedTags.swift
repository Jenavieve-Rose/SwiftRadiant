// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/fakkcompat/fc_tiki.cpp` `LerpedSample`, `LerpedChannel`, `LerpOrientation` and
// `Tag_LerpedOrientation` (a `refEntity_t`'s animation fields)
import RadiantFoundation

/// One channel of a drawn entity: its frame pair, old and new, and the cross-blend's.
///
/// These are a `refEntity_t`'s `anim`, `oldanim`, `frame`, `oldframe`, `backlerp` and `crossblend_*` fields, or
/// their `torso_` forms.
public struct TikiLerpedChannel: Equatable, Sendable {
    /// The animation's number.
    public var animation: Int

    /// The animation of the old frame; another than ``animation`` means the old frame isn't used.
    public var oldAnimation: Int

    /// The new frame.
    public var frame: Int

    /// The old frame.
    public var oldFrame: Int

    /// How far back towards the old frame, from 0 (the new frame) to 1 (the old).
    public var backlerp: Float

    /// The number of the animation being blended out of.
    public var crossBlendAnimation: Int

    /// That animation's new frame.
    public var crossBlendFrame: Int

    /// That animation's old frame.
    public var crossBlendOldFrame: Int

    /// How far back towards that animation's old frame.
    public var crossBlendBacklerp: Float

    /// How far the cross-blend has gone, from 0 to 1; 1 or more, or less than 0, is no cross-blend.
    public var crossBlendLerp: Float

    /// Creates a channel at one frame with no cross-blend.
    ///
    /// - Parameters:
    ///   - animation: The animation's number.
    ///   - frame: The new frame.
    ///   - oldFrame: The old frame.
    ///   - backlerp: How far back towards the old frame.
    public init(animation: Int, frame: Int, oldFrame: Int? = nil, backlerp: Float = 0) {
        self.animation = animation
        oldAnimation = animation
        self.frame = frame
        self.oldFrame = oldFrame ?? frame
        self.backlerp = backlerp
        crossBlendAnimation = -1
        crossBlendFrame = 0
        crossBlendOldFrame = 0
        crossBlendBacklerp = 0
        crossBlendLerp = 1
    }
}

/// What a drawn entity's animation fields say about its pose (`refEntity_t`).
public struct TikiLerpedPose: Equatable, Sendable {
    /// The legs channel; also the frames a vertex-animated model's tag is read between.
    public var legs: TikiLerpedChannel

    /// The torso channel.
    public var torso: TikiLerpedChannel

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
    public init(legs: TikiLerpedChannel, torso: TikiLerpedChannel, useLegs: Bool, useTorso: Bool) {
        self.legs = legs
        self.torso = torso
        self.useLegs = useLegs
        self.useTorso = useTorso
    }
}

extension TikiModel {
    /// Returns a tag where the renderer draws it: between the entity's frames, with its cross-blends, torso and
    /// bone controllers (`Tag_LerpedOrientation`).
    ///
    /// A vertex-animated model's tag is blended between the old frame and the new, with its axes made unit
    /// length again.
    ///
    /// - Parameters:
    ///   - tag: The tag's number.
    ///   - pose: The entity's animation fields.
    ///   - entityScale: The entity's scale.
    ///   - controllers: The entity's bone controllers.
    /// - Returns: The placement, or the identity when the model, animations or tag don't have it.
    public func lerpedTagOrientation(
        _ tag: Int, pose: TikiLerpedPose, scale entityScale: Float = 1, controllers: [BoneController] = []
    ) -> TagOrientation {
        guard isSkeletal else {
            let legs = pose.legs
            let old = legs.oldAnimation == legs.animation ? legs.oldFrame : legs.frame
            let from = vertexTag(tag, animation: legs.animation, frame: old, scale: entityScale)
            let to = vertexTag(tag, animation: legs.animation, frame: legs.frame, scale: entityScale)
            return .interpolated(from: from, to: to, fraction: 1 - legs.backlerp)
        }
        var legs = pose.useLegs || !pose.useTorso ? lerpedChannel(pose.legs) : nil
        let torso = pose.useTorso ? lerpedChannel(pose.torso) : nil
        if legs == nil, pose.useTorso {
            legs = torso  // a torso animation alone poses the whole body
        }
        return skeletalTag(tag, legs: legs, torso: torso, scale: entityScale, controllers: controllers)
    }

    /// Returns a channel sampled between its frames as the renderer poses a drawn entity (`LerpedChannel`).
    ///
    /// - Parameter frames: The channel's frames.
    /// - Returns: The channel, or `nil` when its animation isn't a skeletal one of this model.
    private func lerpedChannel(_ frames: TikiLerpedChannel) -> AnimationChannel? {
        let old = frames.oldAnimation == frames.animation ? frames.oldFrame : frames.frame
        guard let to = lerpedSample(frames.animation, frame: frames.frame, oldFrame: old, backlerp: frames.backlerp)
        else { return nil }
        let lerp = frames.crossBlendLerp
        if lerp >= 0, lerp < 1,
            let from = lerpedSample(
                frames.crossBlendAnimation, frame: frames.crossBlendFrame, oldFrame: frames.crossBlendOldFrame,
                backlerp: frames.crossBlendBacklerp)
        {
            return AnimationChannel(to: to, from: from, blend: lerp)
        }
        return AnimationChannel(to: to)
    }

    /// Returns an animation sampled between two frames (`LerpedSample`).
    ///
    /// - Returns: The sample, or `nil` when the animation isn't a skeletal one of this model.
    private func lerpedSample(_ index: Int, frame: Int, oldFrame: Int, backlerp: Float) -> AnimationSample? {
        guard case .skeletal(let animation)? = animation(index)?.frames else { return nil }
        return .betweenFrames(of: animation, frame: frame, oldFrame: oldFrame, backlerp: backlerp)
    }
}
