// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `AnimSample`, `AnimChannel`, `PoseInput`, `SampleBetweenFrames` and `SampleAnim` in the reference's
// `engine/formats/src/skeletal.cpp` and `skeletal.h`; `Channel` in `engine/fakkcompat/fc_tiki.cpp`

/// One animation sampled at a time (`AnimSample`).
///
/// A looping sample wraps its time over the animation; one that doesn't holds the last frame.
///
/// ```swift
/// let sample = AnimationSample(animation: run, time: 0.25)
/// let local = sample.bonePoses()
/// ```
public struct AnimationSample: Equatable, Sendable {
    /// The animation.
    public var animation: SkeletalAnimation

    /// The time into the animation, in seconds.
    public var time: Float

    /// Whether the time wraps round the animation's end.
    public var loops: Bool

    /// Creates a sample.
    ///
    /// - Parameters:
    ///   - animation: The animation.
    ///   - time: The time into it, in seconds.
    ///   - loops: Whether the time wraps round the end.
    public init(animation: SkeletalAnimation, time: Float, loops: Bool = true) {
        self.animation = animation
        self.time = time
        self.loops = loops
    }

    /// Returns the sample at the start of a frame, which shows that frame's own key (`Channel`, `fc_tiki.cpp`).
    ///
    /// - Parameters:
    ///   - frame: The frame, clamped to the animation's.
    ///   - animation: The animation.
    /// - Returns: A sample that doesn't loop.
    public static func atFrame(_ frame: Int, of animation: SkeletalAnimation) -> AnimationSample {
        let last = animation.frames.count - 1
        let clamped = frame < 0 ? 0 : (frame >= last + 1 ? last : frame)
        return AnimationSample(animation: animation, time: Float(clamped) * animation.frameTime, loops: false)
    }

    /// Returns the sample a render entity's frame pair shows (`SampleBetweenFrames`).
    ///
    /// Backlerp 1 is the old frame and 0 the new. Only neighbouring frames blend (the client game steps one frame
    /// at a time, forwards or, for delta-driven animations, backwards), including the wrap between the last frame
    /// and the first; any other jump shows the new frame.
    ///
    /// - Parameters:
    ///   - animation: The animation.
    ///   - frame: The new frame.
    ///   - oldFrame: The old frame.
    ///   - backlerp: How far back towards the old frame, from 0 to 1.
    /// - Returns: The sample.
    public static func betweenFrames(
        of animation: SkeletalAnimation, frame: Int, oldFrame: Int, backlerp: Float
    ) -> AnimationSample {
        let n = animation.frames.count
        let f = frame < 0 ? 0 : (frame >= n ? n - 1 : frame)
        let o = oldFrame < 0 ? 0 : (oldFrame >= n ? n - 1 : oldFrame)
        let t = 1 - (backlerp < 0 ? 0 : (backlerp > 1 ? 1 : backlerp))  // 0 at the old frame
        var position = Float(f)
        var loops = false
        if f == o + 1 || f == o - 1 {
            position = Float(o) + Float(f - o) * t
        } else if n > 1, o == n - 1, f == 0 {
            position = Float(o) + t  // past the last frame, wrapping to the first
            loops = true
        } else if n > 1, o == 0, f == n - 1 {
            position = Float(n) - t  // before the first frame, wrapping to the last
            loops = true
        }
        return AnimationSample(animation: animation, time: position * animation.frameTime, loops: loops)
    }

    /// Returns each bone's local pose at the sample's time (`SampleAnim`), blending between the two frames either
    /// side of it.
    ///
    /// - Returns: One pose per bone of the animation.
    public func bonePoses() -> [BonePose] {
        let frames = animation.frames
        let count = frames.count
        var position = time / animation.frameTime
        if !position.isFinite || position < 0 { position = 0 }
        var (first, second, fraction) = (0, 0, Float(0))
        if loops {
            position = position.truncatingRemainder(dividingBy: Float(count))
            first = min(Int(position), count - 1)
            second = (first + 1) % count
            fraction = position - Float(first)
        } else if position >= Float(count - 1) {
            (first, second) = (count - 1, count - 1)
        } else {
            first = Int(position)
            second = first + 1
            fraction = position - Float(first)
        }
        return BonePose.blended(frames[first].bones, frames[second].bones, fraction: fraction)
    }
}

/// One animation channel: an animation, perhaps cross-blending out of another (`AnimChannel`).
///
/// The result is ``from`` weighted `1 - blend` and ``to`` weighted ``blend``.
public struct AnimationChannel: Equatable, Sendable {
    /// The animation playing now.
    public var to: AnimationSample

    /// The animation being blended out of, or `nil` for none.
    public var from: AnimationSample?

    /// How far the cross-blend has gone, from 0 (all ``from``) to 1 (all ``to``).
    public var blend: Float

    /// Creates a channel.
    ///
    /// - Parameters:
    ///   - to: The animation playing now.
    ///   - from: The animation being blended out of, or `nil`.
    ///   - blend: How far the cross-blend has gone.
    public init(to: AnimationSample, from: AnimationSample? = nil, blend: Float = 1) {
        self.to = to
        self.from = from
        self.blend = blend
    }
}

/// The animations that pose a skeleton (`PoseInput`).
///
/// The legs channel drives the bones flagged ``SkeletalBone/legFlag`` and the torso channel the rest; with no
/// torso channel the legs drive every bone.
public struct PoseInput: Equatable, Sendable {
    /// The legs channel, or the whole body's when there is no torso channel.
    public var legs: AnimationChannel

    /// The torso channel, or `nil`.
    public var torso: AnimationChannel?

    /// Creates the input.
    ///
    /// - Parameters:
    ///   - legs: The legs channel.
    ///   - torso: The torso channel, or `nil`.
    public init(legs: AnimationChannel, torso: AnimationChannel? = nil) {
        self.legs = legs
        self.torso = torso
    }
}
