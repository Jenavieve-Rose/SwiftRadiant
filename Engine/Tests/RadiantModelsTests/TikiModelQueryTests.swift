// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/fakkcompat/fc_tiki.cpp` queries, checked on retail models
import RadiantFoundation
import RadiantModels
import RadiantTestSupport
import Testing

/// The game's model queries on a few retail models: numbering, lookups, commands, picks and tags.
@Suite("TIKI model queries", .tags(.retailData))
struct TikiModelQueryTests {
    /// Loads a retail model.
    private static func model(_ name: String) throws -> TikiModel {
        let data = try RetailAssets()
        return try #require(TikiModel(named: name) { data.contents(atPath: $0) })
    }

    @Test("Animations are numbered by alias and found in any case", RetailData.enabled)
    func numbering() throws {
        let flashbang = try Self.model("models/weapon_flashbang.tik")
        #expect(flashbang.animationIndex(named: "IDLE") == 1)
        #expect(flashbang.animationName(0) == "fire")
        #expect(flashbang.animationIndex(named: "missing") == nil)
        #expect(TikiModel(named: "*3") { _ in [] } == nil)
    }

    @Test("Numbers out of range give empty answers", RetailData.enabled)
    func outOfRange() throws {
        let julie = try Self.model("models/julie.tik")
        let count = julie.animations.count
        #expect(julie.animationName(count) == nil && julie.frameCount(animation: -1) == 0)
        #expect(julie.time(animation: count) == 0 && julie.delta(animation: -1) == Vector3(0, 0, 0))
        #expect(julie.commands(animation: count, frame: 0, for: .server) == [])
        #expect(julie.tagOrientation(julie.tagNames.count, animation: 0, frame: 0) == .identity)
        #expect(julie.tagOrientation(0, animation: count, frame: 0) == .identity)
        #expect(julie.frameBounds(animation: -1, frame: 0, scale: 2) == julie.bounds(scale: 2))
    }

    @Test("Commands on last and end are moved to the last frame", RetailData.enabled)
    func commandFrames() throws {
        let julie = try Self.model("models/julie.tik")
        for animation in julie.animations {
            for command in animation.serverCommands + animation.clientCommands {
                #expect(command.frame >= TikiFrame.entry && command.frame < animation.frames.frameCount)
            }
        }
    }

    @Test("A random pick follows the weights over the aliases with digits", RetailData.enabled)
    func randomPick() throws {
        let julie = try Self.model("models/julie.tik")
        let first = try #require(julie.animationIndex(named: "box_pose_1"))
        #expect(julie.randomAnimation(named: "box_pose_") { 0 } == first)
        let last = julie.animations.lastIndex { $0.alias.hasPrefix("box_pose_") }
        #expect(julie.randomAnimation(named: "box_pose_") { 0.999 } == last)
        #expect(julie.randomAnimation(named: "no_such_alias") { 0 } == nil)
    }

    @Test("A drawn entity at one frame has the tag the frame query gives", RetailData.enabled)
    func lerpedMatchesFrame() throws {
        let julie = try Self.model("models/julie.tik")
        let tag = try #require(julie.tagIndex(named: "tag_weapon_right"))
        let run = try #require(julie.animationIndex(named: "idle"))
        let channel = TikiLerpedChannel(animation: run, frame: 3)
        let pose = TikiLerpedPose(legs: channel, torso: channel, useLegs: true, useTorso: false)
        let plain = julie.tagOrientation(tag, animation: run, frame: 3, scale: 1.5)
        #expect(julie.lerpedTagOrientation(tag, pose: pose, scale: 1.5) == plain)
        let legs = TikiChannelFrame(animation: run, frame: 3)
        let torsoOnly = TikiFramePose(legs: legs, torso: legs, useLegs: false, useTorso: true)
        #expect(julie.tagOrientation(tag, pose: torsoOnly, scale: 1.5) == plain)
        #expect(plain != .identity)
    }
}
