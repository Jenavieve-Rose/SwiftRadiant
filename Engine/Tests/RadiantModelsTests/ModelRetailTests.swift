// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `testEveryTanLoadsAndItsVerticesSitInsideEachFramesBounds`, `testEverySkbAndSkaLoadsWithNormalised…`
// and `testSkinnedMeshesFillTheExportersFrameBounds` in the reference's `tests/unit/ModelTests.cpp`
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantModels

/// Every retail skeletal model, skeletal animation and TAN model decodes (chunks 5.2 and 5.3).
///
/// The counts are of pak entries, so a file patched in a later pak counts twice, as in the reference's tests. The
/// files no reader can load are its list: two truncated test animations and a zero-filled model, none named by
/// any TIKI file.
@Suite("Retail models")
struct ModelRetailTests {
    /// The retail animations that are truncated.
    private static let corruptAnimations: Set = [
        "models/monster/grawlix/marktest.ska", "models/players/newjulie/marktest.ska",
    ]

    /// The retail TAN file that isn't one.
    private static let corruptTAN: Set = ["models/monster/spad/body/back/body_unhide.tan"]

    /// A test animation whose float quaternions are up to 0.0084 from unit length.
    private static let looseQuaternions: Set = ["models/monster/horde/horde_test.ska"]

    @Test("Every retail SKB decodes", .tags(.retailData), RetailData.enabled)
    func everySkeletalModelDecodes() throws {
        let files = try SkeletalRetailFiles()
        let entries = files.entries(withExtension: "skb")
        for entry in entries {
            let model = try SkeletalModel(bytes: try files.contents(of: entry), file: entry.name)
            #expect(!model.bones.isEmpty, "\(entry.name)")
        }
        #expect(entries.count == 37)
    }

    @Test(
        "Every retail SKA but the two truncated ones decodes with unit quaternions", .tags(.retailData),
        RetailData.enabled)
    func everySkeletalAnimationDecodes() throws {
        let files = try SkeletalRetailFiles()
        let entries = files.entries(withExtension: "ska")
        var (decoded, worst) = (0, Float(0))
        for entry in entries {
            let key = entry.name.lowercased()
            let bytes = try files.contents(of: entry)
            guard !Self.corruptAnimations.contains(key) else {
                #expect(throws: MalformedDataError.self, "\(entry.name)") {
                    try SkeletalAnimation(bytes: bytes, file: key)
                }
                continue
            }
            let animation = try SkeletalAnimation(bytes: bytes, file: entry.name)
            decoded += 1
            for bone in animation.frames.flatMap(\.bones) {
                let q = bone.rotation
                let error = abs((q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w).squareRoot() - 1)
                if Self.looseQuaternions.contains(key) {
                    #expect(error < 0.01, "\(entry.name)")
                } else {
                    worst = max(worst, error)
                }
            }
        }
        #expect(entries.count == 1278)
        #expect(decoded == 1276)
        #expect(worst < 0.001)
    }

    @Test(
        "Every retail TAN but one decodes, its vertices inside each frame's bounds", .tags(.retailData),
        RetailData.enabled)
    func everyTANDecodes() throws {
        let files = try SkeletalRetailFiles()
        let entries = files.entries(withExtension: "tan")
        var decoded = 0
        for entry in entries {
            let bytes = try files.contents(of: entry)
            guard !Self.corruptTAN.contains(entry.name.lowercased()) else {
                #expect(throws: MalformedDataError.self, "\(entry.name)") {
                    try TANModel(bytes: bytes, file: entry.name)
                }
                continue
            }
            let model = try TANModel(bytes: bytes, file: entry.name)
            decoded += 1
            #expect(Self.verticesInsideBounds(model), "\(entry.name)")
        }
        #expect(entries.count == 576)
        #expect(decoded == 575)
    }

    @Test("Skinned meshes fill the bounds the exporter stored in each frame", .tags(.retailData), RetailData.enabled)
    func skinnedMeshesFillTheFrameBounds() throws {
        let files = try SkeletalRetailFiles()
        let cases = [
            ("models/players/newjulie/julie_base.skb", "models/players/newjulie/attack_1.ska"),
            ("models/players/newjulie/julie_base.skb", "models/players/newjulie/run_norm.ska"),
            ("models/npc/gruff/gruff_base.skb", "models/npc/gruff/walk.ska"),
            ("models/npc/otto/otto_base.skb", "models/npc/otto/otto_run.ska"),
            ("models/monster/creeper/creeper_base.skb", "models/monster/creeper/creeper_attack1.ska"),
            ("models/npc/edenfemale/edenfem_base.skb", "models/npc/edenfemale/walk.ska"),
        ]
        for (modelPath, animationPath) in cases {
            let model = try SkeletalTagTests.load(files, modelPath) { try SkeletalModel(bytes: $0, file: $1) }
            let animation = try SkeletalTagTests.load(files, animationPath) {
                try SkeletalAnimation(bytes: $0, file: $1)
            }
            for (index, frame) in animation.frames.enumerated() {
                let pose = model.composed(frame.bones)
                let box = Bounds(containing: model.surfaces.flatMap { model.skinnedPositions(of: $0, in: pose) })
                let stored = frame.bounds
                for axis in 0..<3 {
                    #expect(abs(box.minimum[axis] - stored.minimum[axis]) <= 1.5, "\(animationPath) frame \(index)")
                    #expect(abs(box.maximum[axis] - stored.maximum[axis]) <= 1.5, "\(animationPath) frame \(index)")
                }
            }
        }
    }

    /// Returns whether every decoded vertex of every frame lies inside that frame's stored bounds, within 0.001.
    ///
    /// - Parameter model: The model.
    /// - Returns: `true` when they all do.
    private static func verticesInsideBounds(_ model: TANModel) -> Bool {
        for surface in model.surfaces {
            for (index, frame) in model.frames.enumerated() {
                let low = frame.bounds.minimum - Vector3(repeating: 0.001)
                let high = frame.bounds.maximum + Vector3(repeating: 0.001)
                let outside = model.positions(of: surface, frame: index).contains { point in
                    any(point .< low) || any(point .> high)
                }
                if outside { return false }
            }
        }
        return true
    }
}
