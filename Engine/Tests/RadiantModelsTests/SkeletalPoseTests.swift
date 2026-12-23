// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SampleAnim`, `SampleBetweenFrames`, `ComposePose` and `TanTag` in the reference's
// `engine/formats/src/skeletal.cpp` and `engine/fakkcompat/fc_tiki.cpp`
import Foundation
import RadiantFoundation
import Testing

@testable import RadiantModels

/// Frame sampling, bone controllers and tags on the sample files (chunks 5.4 and 5.5).
///
/// The sample skeleton's child bone sits 10 units along the root's x axis; the animation's second frame turns the
/// root a quarter turn, which carries the child to (0, -10, 0).
@Suite("Skeletal poses")
struct SkeletalPoseTests {
    private let model: SkeletalModel
    private let animation: SkeletalAnimation

    init() throws {
        model = try SkeletalModel(bytes: ModelSampleFiles.skeletalModel(), file: "sample.skb")
        animation = try SkeletalAnimation(bytes: ModelSampleFiles.skeletalAnimation(), file: "sample.ska")
    }

    /// Returns the child bone's origin for a sample.
    private func child(_ sample: AnimationSample, controllers: [BoneController] = []) throws -> Vector3 {
        try model.pose(for: PoseInput(legs: AnimationChannel(to: sample)), controllers: controllers).bones[1].origin
    }

    /// Returns whether two vectors agree within a tolerance.
    private func close(_ a: Vector3, _ b: Vector3, within tolerance: Float = 1e-3) -> Bool {
        abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance && abs(a.z - b.z) <= tolerance
    }

    @Test("Frames sample at their times, blend between, wrap when looping and hold when not")
    func sampling() throws {
        let diagonal = Float(10) * Float(0.5).squareRoot()
        #expect(close(try child(AnimationSample(animation: animation, time: 0)), Vector3(10, 0, 0)))
        #expect(close(try child(AnimationSample(animation: animation, time: 0.1)), Vector3(0, -10, 0)))
        #expect(close(try child(AnimationSample(animation: animation, time: 0.05)), Vector3(diagonal, -diagonal, 0)))
        #expect(close(try child(AnimationSample(animation: animation, time: 0.15)), Vector3(diagonal, -diagonal, 0)))
        #expect(close(try child(AnimationSample(animation: animation, time: 0.5, loops: false)), Vector3(0, -10, 0)))
        #expect(close(try child(AnimationSample(animation: animation, time: -1)), Vector3(10, 0, 0)))
        #expect(AnimationSample.atFrame(9, of: animation).time == animation.frameTime)
        #expect(AnimationSample.atFrame(-3, of: animation).time == 0)
    }

    @Test("A frame pair blends neighbours, wraps at the ends and otherwise shows the new frame")
    func framePairs() {
        var long = animation
        long.frames += long.frames + long.frames  // six frames
        let step = long.frameTime
        let forward = AnimationSample.betweenFrames(of: long, frame: 3, oldFrame: 2, backlerp: 0.25)
        #expect(forward.time == (2 + 0.75) * step && !forward.loops)
        let backward = AnimationSample.betweenFrames(of: long, frame: 2, oldFrame: 3, backlerp: 0.25)
        #expect(backward.time == (3 - 0.75) * step)
        let wrap = AnimationSample.betweenFrames(of: long, frame: 0, oldFrame: 5, backlerp: 0.5)
        #expect(wrap.time == 5.5 * step && wrap.loops)
        let wrapBack = AnimationSample.betweenFrames(of: long, frame: 5, oldFrame: 0, backlerp: 0.5)
        #expect(wrapBack.time == 5.5 * step && wrapBack.loops)
        let jump = AnimationSample.betweenFrames(of: long, frame: 4, oldFrame: 1, backlerp: 0.5)
        #expect(jump.time == 4 * step && !jump.loops)
    }

    @Test("A controller turns its bone's axes, and its children follow")
    func controllers() throws {
        let rest = AnimationSample(animation: animation, time: 0)
        let quarter = Quaternion(x: 0, y: 0, z: Float(0.5).squareRoot(), w: Float(0.5).squareRoot())
        let turned = try child(rest, controllers: [BoneController(bone: 0, rotation: quarter)])
        #expect(close(turned, Vector3(0, -10, 0)))
        let eighth = Quaternion(x: 0, y: 0, z: Float(sin(Double.pi / 8)), w: Float(cos(Double.pi / 8)))
        let twice = try child(
            rest, controllers: [BoneController(bone: 0, rotation: eighth), BoneController(bone: 0, rotation: eighth)])
        #expect(close(twice, Vector3(0, -10, 0)))
        let ownBone = try model.pose(
            for: PoseInput(legs: AnimationChannel(to: rest)), controllers: [BoneController(bone: 1, rotation: quarter)])
        #expect(close(ownBone.bones[1].origin, Vector3(10, 0, 0)))
        #expect(close(ownBone.bones[1].axis.forward, Vector3(0, -1, 0)))
    }

    @Test("Skinning places each vertex at its weighted bones")
    func skinning() throws {
        let pose = model.composed(animation.frames[1].bones)
        let positions = model.skinnedPositions(of: try #require(model.surfaces.first), in: pose)
        #expect(close(positions[0], Vector3(0, -10, 0)))
        #expect(close(positions[2], Vector3(2, -10, 0)))
    }

    @Test("TAN frames decode, blend and carry their tags")
    func tanFrames() throws {
        let tan = try TANModel(bytes: ModelSampleFiles.tanModel(), file: "sample.tan")
        let surface = try #require(tan.surfaces.first)
        #expect(tan.positions(of: surface, frame: 0) == [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(2, 0, 0)])
        #expect(tan.positions(of: surface, frame: 1) == [Vector3(0, 0, 4), Vector3(2, 0, 4), Vector3(4, 0, 4)])
        #expect(tan.positions(of: surface, from: 0, to: 1, fraction: 0.5)[2] == Vector3(3, 0, 2))
        #expect(tan.tag(0, frame: 7)?.origin == Vector3(3, 0, 0))
        #expect(tan.tag(0, frame: -1)?.origin == Vector3(1, 0, 0))
        #expect(tan.tag(1, frame: 0) == nil)
        #expect(tan.tagIndex(named: "TAG_BARREL") == 0)
        #expect(tan.tag(0, frame: 1)?.scaled(by: 2).origin == Vector3(6, 0, 0))
        #expect(TANModel.decodedNormal(0) == Vector3(0, 0, 1))
    }

    @Test("Tags blend between placements with unit axes")
    func tagBlend() {
        let turned = TagOrientation(
            origin: Vector3(4, 0, 0),
            axis: Axis(
                boneRotation: Quaternion(
                    x: 0, y: 0, z: Float(0.5).squareRoot(), w: Float(0.5).squareRoot())))
        let half = TagOrientation.interpolated(from: .identity, to: turned, fraction: 0.5)
        #expect(half.origin == Vector3(2, 0, 0))
        #expect(close(half.axis.forward, Vector3(Float(0.5).squareRoot(), -Float(0.5).squareRoot(), 0), within: 1e-6))
        #expect(abs(half.axis.left.length - 1) < 1e-6)
    }
}
