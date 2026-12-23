// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `testLegsTorsoSplitAndCrossBlend` in the reference's `tests/unit/ModelTests.cpp`
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantModels

/// The legs and torso channels and cross-blends on Julie's skeleton (chunk 5.5).
@Suite("Skeletal blends")
struct SkeletalBlendTests {
    /// Julie's skeleton and two of her animations.
    private struct Julie {
        /// The skeleton.
        let model: SkeletalModel

        /// A legs animation.
        let run: SkeletalAnimation

        /// A torso animation.
        let attack: SkeletalAnimation

        /// Loads them from the retail paks.
        init() throws {
            let files = try SkeletalRetailFiles()
            let folder = "models/players/newjulie"
            model = try SkeletalTagTests.load(files, "\(folder)/julie_base.skb") {
                try SkeletalModel(bytes: $0, file: $1)
            }
            run = try SkeletalTagTests.load(files, "\(folder)/run_norm.ska") {
                try SkeletalAnimation(bytes: $0, file: $1)
            }
            attack = try SkeletalTagTests.load(files, "\(folder)/attack_1.ska") {
                try SkeletalAnimation(bytes: $0, file: $1)
            }
        }

        /// Returns a bone's model-space origin in a pose.
        func origin(_ bone: String, in pose: SkeletalPose) throws -> Vector3 {
            pose.bones[try #require(model.boneIndex(named: bone))].origin
        }
    }

    @Test("Leg bones follow the legs channel and the rest the torso's", .tags(.retailData), RetailData.enabled)
    func legsAndTorsoSplit() throws {
        let julie = try Julie()
        let run = AnimationChannel(to: AnimationSample(animation: julie.run, time: 0.2))
        let attack = AnimationChannel(to: AnimationSample(animation: julie.attack, time: 0.2))
        let legsOnly = try julie.model.pose(for: PoseInput(legs: run))
        let torsoOnly = try julie.model.pose(for: PoseInput(legs: attack))
        let split = try julie.model.pose(for: PoseInput(legs: run, torso: attack))
        #expect(try julie.origin("Bip01 L Foot", in: split) == julie.origin("Bip01 L Foot", in: legsOnly))
        #expect(try julie.origin("Bip01 L Foot", in: split) != julie.origin("Bip01 L Foot", in: torsoOnly))
        #expect(julie.model.bones[try #require(julie.model.boneIndex(named: "Bip01 L Thigh"))].isLeg)
        #expect(!julie.model.bones[try #require(julie.model.boneIndex(named: "Bip01 Head"))].isLeg)
    }

    @Test("A cross-blend runs from the old animation at 0 to the new at 1", .tags(.retailData), RetailData.enabled)
    func crossBlend() throws {
        let julie = try Julie()
        let run = AnimationSample(animation: julie.run, time: 0.2)
        let attack = AnimationSample(animation: julie.attack, time: 0.2)
        let pose = { (blend: Float) throws(PoseError) -> SkeletalPose in
            try julie.model.pose(for: PoseInput(legs: AnimationChannel(to: attack, from: run, blend: blend)))
        }
        let legsOnly = try julie.model.pose(for: PoseInput(legs: AnimationChannel(to: run)))
        let torsoOnly = try julie.model.pose(for: PoseInput(legs: AnimationChannel(to: attack)))
        let hand = "Bip01 R Hand"
        // Weight 0 renormalises the old animation's quaternions, which can move a last bit.
        let near = { (a: Vector3, b: Vector3) in
            abs(a.x - b.x) <= 1e-4 && abs(a.y - b.y) <= 1e-4 && abs(a.z - b.z) <= 1e-4
        }
        #expect(near(try julie.origin(hand, in: try pose(0)), try julie.origin(hand, in: legsOnly)))
        #expect(near(try julie.origin(hand, in: try pose(1)), try julie.origin(hand, in: torsoOnly)))
        let (start, end, half) = (
            try julie.origin(hand, in: try pose(0)), try julie.origin(hand, in: try pose(1)),
            try julie.origin(hand, in: try pose(0.5))
        )
        for axis in 0..<3 {
            #expect(half[axis] >= min(start[axis], end[axis]) - 5)
            #expect(half[axis] <= max(start[axis], end[axis]) + 5)
        }
    }

    @Test("An animation for another skeleton is refused", .tags(.retailData), RetailData.enabled)
    func mismatchedSkeleton() throws {
        let julie = try Julie()
        var wrong = julie.run
        wrong.boneCount = 40
        let expected = PoseError.boneCountMismatch(
            animation: wrong.name, animationBones: 40, modelBones: julie.model.bones.count)
        #expect(throws: expected) {
            try julie.model.pose(for: PoseInput(legs: AnimationChannel(to: AnimationSample(animation: wrong, time: 0))))
        }
    }
}
