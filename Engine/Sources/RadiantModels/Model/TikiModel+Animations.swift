// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/fakkcompat/fc_tiki.cpp` `NumSkins`, `CalculateBounds`, `Anim_NameForNum`,
// `Anim_NumForName`, `Anim_Random`, `Anim_NumFrames`, `Anim_Time`, `Anim_Delta`, `Anim_AbsoluteDelta`,
// `Anim_Flags`, `Anim_CrossblendTime`, `Frame_Delta`, `Frame_Time`, `Frame_Bounds` and `Frame_Radius`
public import RadiantFoundation

extension TikiModel {
    /// The most skins any surface has (`NumSkins`).
    public var skinCount: Int { surfaces.reduce(0) { max($0, $1.skinCount) } }

    /// Returns the model's box at a scale (`CalculateBounds`).
    ///
    /// - Parameter entityScale: The entity's scale, applied with the `.tik` scale.
    /// - Returns: The box.
    public func bounds(scale entityScale: Float) -> Bounds {
        let s = entityScale * scale
        return Bounds(minimum: bounds.minimum * s, maximum: bounds.maximum * s)
    }

    /// Returns an animation, or `nil` for a number out of range.
    ///
    /// - Parameter index: The animation's number.
    /// - Returns: The animation.
    public func animation(_ index: Int) -> TikiModelAnimation? {
        animations.indices.contains(index) ? animations[index] : nil
    }

    /// Returns an animation's alias (`Anim_NameForNum`).
    ///
    /// - Parameter index: The animation's number.
    /// - Returns: The alias, or `nil` for a number out of range.
    public func animationName(_ index: Int) -> String? { animation(index)?.alias }

    /// Returns the number of the first animation with an alias, ignoring case (`Anim_NumForName`).
    ///
    /// - Parameter alias: The alias.
    /// - Returns: The number, or `nil` when no animation has the alias.
    public func animationIndex(named alias: String) -> Int? {
        animations.firstIndex { $0.alias.matchesIgnoringCase(alias) }
    }

    /// Picks at random, by the `.tik` weights, among the animations whose alias is `name` or `name` followed by
    /// digits, ignoring case (`Anim_Random`).
    ///
    /// ```swift
    /// let pain = model.randomAnimation(named: "pain") { game.random.weight() }  // pain, pain1, pain2, …
    /// ```
    ///
    /// - Parameters:
    ///   - name: The alias's stem.
    ///   - randomWeight: Returns a number in `0..<1` (`randweight`); called once, and only when some alias
    ///     matches.
    /// - Returns: The animation's number, or `nil` when none matches.
    public func randomAnimation(named name: String, randomWeight: () -> Float) -> Int? {
        let stem = name.gameBytes.map(\.lowercasedASCII)
        var matches: [Int] = []
        var total: Float = 0
        for (index, animation) in animations.enumerated() {
            let alias = animation.alias.gameBytes.map(\.lowercasedASCII)
            guard alias.count >= stem.count, alias.starts(with: stem),
                alias.dropFirst(stem.count).allSatisfy({ (0x30...0x39).contains($0) })
            else { continue }
            matches.append(index)
            total += animation.definition.weight
        }
        guard let last = matches.last else { return nil }
        let pick = randomWeight() * total
        var sum: Float = 0
        for index in matches {
            sum += animations[index].definition.weight
            if sum > pick { return index }
        }
        return last
    }

    /// Returns an animation's frame count (`Anim_NumFrames`).
    ///
    /// - Parameter index: The animation's number.
    /// - Returns: The count, or 0 for a number out of range.
    public func frameCount(animation index: Int) -> Int { animation(index)?.frames.frameCount ?? 0 }

    /// Returns an animation's total time in seconds (`Anim_Time`).
    ///
    /// - Parameter index: The animation's number.
    /// - Returns: The time, or 0 for a number out of range.
    public func time(animation index: Int) -> Float { animation(index)?.frames.totalTime ?? 0 }

    /// Returns an animation's total movement times the `.tik` scale (`Anim_Delta`).
    ///
    /// - Parameter index: The animation's number.
    /// - Returns: The movement, or zero for a number out of range.
    public func delta(animation index: Int) -> Vector3 {
        guard let found = animation(index) else { return Vector3(0, 0, 0) }
        return found.frames.totalDelta * scale
    }

    /// Returns the sum of every frame's movement taken positive per axis, times the `.tik` scale
    /// (`Anim_AbsoluteDelta`): an animation that steps forward and back has no total delta but does move.
    ///
    /// - Parameter index: The animation's number.
    /// - Returns: The movement, or zero for a number out of range.
    public func absoluteDelta(animation index: Int) -> Vector3 {
        guard let frames = animation(index)?.frames else { return Vector3(0, 0, 0) }
        var sum = Vector3(0, 0, 0)
        for frame in 0..<frames.frameCount {
            let d = frames.delta(ofFrame: frame)
            sum = Vector3(sum.x + abs(d.x), sum.y + abs(d.y), sum.z + abs(d.z))
        }
        return sum * scale
    }

    /// Returns an animation's flags (`Anim_Flags`).
    ///
    /// - Parameter index: The animation's number.
    /// - Returns: The flags, or none for a number out of range.
    public func flags(animation index: Int) -> TikiAnimationFlags { animation(index)?.definition.flags ?? [] }

    /// Returns an animation's cross-blend time in milliseconds, 0 when the `.tik` leaves it to the default
    /// (`Anim_CrossblendTime`).
    ///
    /// - Parameter index: The animation's number.
    /// - Returns: The time, or 0 for a number out of range.
    public func crossBlendTime(animation index: Int) -> Int { max(animation(index)?.definition.crossBlend ?? 0, 0) }

    /// Returns a frame's movement times the `.tik` scale (`Frame_Delta`).
    ///
    /// - Parameters:
    ///   - index: The animation's number.
    ///   - frame: The frame.
    /// - Returns: The movement, or zero for an animation or frame out of range.
    public func frameDelta(animation index: Int, frame: Int) -> Vector3 {
        guard let frames = animation(index)?.frames, (0..<frames.frameCount).contains(frame) else {
            return Vector3(0, 0, 0)
        }
        return frames.delta(ofFrame: frame) * scale
    }

    /// Returns a frame's time in seconds (`Frame_Time`): a skeletal animation's frame time, or the `.tan` file's
    /// time of the frame, clamped to its frames.
    ///
    /// - Parameters:
    ///   - index: The animation's number.
    ///   - frame: The frame.
    /// - Returns: The time, or 0 for an animation out of range.
    public func frameTime(animation index: Int, frame: Int) -> Float {
        switch animation(index)?.frames {
        case .skeletal(let animation): animation.frameTime
        case .vertex(let model): model.frames[Self.clamped(frame, count: model.frames.count)].frameTime
        case nil: 0
        }
    }

    /// Returns a frame's box, moved by the `.tik` origin and scaled (`Frame_Bounds`); the frame is clamped to the
    /// animation's.
    ///
    /// - Parameters:
    ///   - index: The animation's number.
    ///   - frame: The frame.
    ///   - entityScale: The entity's scale, applied with the `.tik` scale.
    /// - Returns: The box, or the model's for an animation out of range.
    public func frameBounds(animation index: Int, frame: Int, scale entityScale: Float) -> Bounds {
        guard let frames = animation(index)?.frames else { return bounds(scale: entityScale) }
        let box = frames.bounds(ofFrame: Self.clamped(frame, count: frames.frameCount))
        let s = entityScale * scale
        let origin = definition.origin
        return Bounds(minimum: (box.minimum + origin) * s, maximum: (box.maximum + origin) * s)
    }

    /// Returns the length of the vector of a frame's largest extent on each axis, unscaled by the entity
    /// (`Frame_Radius`).
    ///
    /// - Parameters:
    ///   - index: The animation's number.
    ///   - frame: The frame.
    /// - Returns: The radius.
    public func frameRadius(animation index: Int, frame: Int) -> Float {
        let box = frameBounds(animation: index, frame: frame, scale: 1)
        let (lo, hi) = (box.minimum, box.maximum)
        return Vector3(max(abs(lo.x), abs(hi.x)), max(abs(lo.y), abs(hi.y)), max(abs(lo.z), abs(hi.z))).length
    }

    /// Clamps a frame to `0..<count`.
    ///
    /// - Parameters:
    ///   - frame: The frame.
    ///   - count: The number of frames, at least 1.
    /// - Returns: The frame inside the range.
    static func clamped(_ frame: Int, count: Int) -> Int {
        frame < 0 ? 0 : (frame >= count ? count - 1 : frame)
    }
}
