// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `testPoseMatchesTheReferenceTagValues` in the reference's `tests/unit/ModelTests.cpp`, and the output
// of its `scripts/skeletal-reference.py`
import Foundation
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantModels

/// Tag positions over animation frames against the reference's golden file (T5.2).
///
/// `Fixtures/skeletal-tags.txt` holds, for five characters in three animations each at three times, the
/// model-space origin and axes of every tag and of the head bone, printed with four decimals by an evaluator that
/// shares no code with the reference's. Each line is rebuilt from the port's pose and compared as text; a value
/// that rounds the other way in the last digit is accepted within 0.01, as the reference's own test does.
@Suite("Skeletal tags")
struct SkeletalTagTests {
    /// The folder of each model in the golden file.
    private static let folders = [
        "julie_base.skb": "models/players/newjulie", "gruff_base.skb": "models/npc/gruff",
        "otto_base.skb": "models/npc/otto", "creeper_base.skb": "models/monster/creeper",
        "edenfem_base.skb": "models/npc/edenfemale",
    ]

    /// The lines that print exactly as the golden file has them, of 414.
    ///
    /// In the other 92, 113 of the 1,104 values
    /// differ by one in the fourth decimal or in the sign of a zero: the port works in single precision, as the
    /// reference does, and the golden file's evaluator in double.
    private static let exactLines = 322

    /// One line of the golden file, split into fields.
    private struct GoldenLine {
        /// The line as written.
        let text: String

        /// The model file's name, the animation's name, the time as written and the bone as written.
        let model: String, animation: String, time: String, bone: String

        /// The origin and the three axis rows.
        let values: [Float]
    }

    /// The models, animations and poses the golden file names, each loaded once.
    private struct PoseCache {
        /// The paks.
        let files: SkeletalRetailFiles

        /// The models by file name and the animations by path.
        var models: [String: SkeletalModel] = [:], animations: [String: SkeletalAnimation] = [:]

        /// The poses by model, animation and time as written.
        var poses: [String: SkeletalPose] = [:]

        /// Returns the model and pose a golden line names, loading what it needs.
        ///
        /// - Parameter line: The line.
        /// - Returns: The model and its pose at the line's time.
        /// - Throws: An error when a file is missing or doesn't decode.
        mutating func pose(for line: GoldenLine) throws -> (SkeletalModel, SkeletalPose) {
            let folder = try #require(SkeletalTagTests.folders[line.model])
            let model =
                try models[line.model]
                ?? SkeletalTagTests.load(files, "\(folder)/\(line.model)") { try SkeletalModel(bytes: $0, file: $1) }
            models[line.model] = model
            let path = "\(folder)/\(line.animation).ska"
            let animation =
                try animations[path]
                ?? SkeletalTagTests.load(files, path) { try SkeletalAnimation(bytes: $0, file: $1) }
            animations[path] = animation
            let key = "\(line.model) \(line.animation) \(line.time)"
            if let pose = poses[key] { return (model, pose) }
            let sample = AnimationSample(animation: animation, time: try #require(Float(line.time)))
            let pose = try model.pose(for: PoseInput(legs: AnimationChannel(to: sample)))
            poses[key] = pose
            return (model, pose)
        }
    }

    @Test("Tags and the head bone match the reference's golden values", .tags(.retailData, .parity), RetailData.enabled)
    func tagsMatchTheGoldenFile() throws {
        var cache = PoseCache(files: try SkeletalRetailFiles())
        let golden = try Self.goldenLines()
        var (exact, pairs) = (0, Set<String>())
        for line in golden {
            let (model, pose) = try cache.pose(for: line)
            let bone = line.bone.replacing("_", with: " ")
            let index = try #require(model.boneIndex(named: bone) ?? model.boneIndex(named: line.bone), "\(line.bone)")
            let placed = pose.bones[index]
            let actual = Self.values(of: placed)
            let printed = actual.map { Double($0).fixedPointText(fractionDigits: 4) }.joined(separator: " ")
            if "\(line.model) \(line.animation) \(line.time) \(line.bone) \(printed)" == line.text { exact += 1 }
            for (value, expected) in zip(actual, line.values) {
                #expect(abs(value - expected) <= 0.01, "\(line.text): \(value)")
            }
            pairs.insert("\(line.model) \(line.animation)")
        }
        #expect(pairs.count == 15)
        #expect(golden.count == 414)
        #expect(exact == Self.exactLines, "\(exact) of \(golden.count) lines print exactly")
    }

    @Test(
        "Julie stands about 100 units tall, her head near the top and her feet near the floor",
        .tags(.retailData), RetailData.enabled)
    func julieStands() throws {
        let files = try SkeletalRetailFiles()
        let julie = try Self.load(files, "models/players/newjulie/julie_base.skb") {
            try SkeletalModel(bytes: $0, file: $1)
        }
        let idle = try Self.load(files, "models/players/newjulie/stand_idle.ska") {
            try SkeletalAnimation(bytes: $0, file: $1)
        }
        let pose = try julie.pose(for: PoseInput(legs: AnimationChannel(to: AnimationSample(animation: idle, time: 0))))
        let origin = { (name: String) throws -> Vector3 in pose.bones[try #require(julie.boneIndex(named: name))].origin
        }
        #expect(abs(try origin("Bip01 Pelvis").z - 61.84) < 0.01)
        #expect(abs(try origin("Bip01 Head").z - 89.72) < 0.01)
        #expect(try origin("Bip01 L Foot").z < 10)
        #expect(try origin("Bip01 R Foot").z < 10)
    }

    /// Returns a placement as the golden file prints it: origin, then the x, y and z axis rows.
    ///
    /// - Parameter placed: The bone's placement.
    /// - Returns: Twelve values.
    private static func values(of placed: TagOrientation) -> [Float] {
        let (o, a) = (placed.origin, placed.axis)
        return [o.x, o.y, o.z] + [a.forward, a.left, a.up].flatMap { [$0.x, $0.y, $0.z] }
    }

    /// Reads and decodes a file from the retail paks.
    ///
    /// - Parameters:
    ///   - files: The paks.
    ///   - path: The game path.
    ///   - decode: The decoder, given the bytes and the path.
    /// - Returns: The decoded file.
    /// - Throws: An error when the file is missing or doesn't decode.
    static func load<Value>(
        _ files: SkeletalRetailFiles, _ path: String, decode: ([UInt8], String) throws -> Value
    ) throws -> Value {
        try decode(try #require(try files.contents(atPath: path), "\(path) is missing"), path)
    }

    /// Reads the golden file's lines, comments left out.
    ///
    /// - Returns: The lines, split into fields.
    /// - Throws: An error when the file can't be read or a line has the wrong number of fields.
    private static func goldenLines() throws -> [GoldenLine] {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/skeletal-tags.txt")
        let text = try String(contentsOf: url, encoding: .utf8)
        return try text.split(separator: "\n").filter { !$0.hasPrefix("#") }.map { line in
            let fields = line.split(separator: " ").map(String.init)
            try #require(fields.count == 16, "\(line)")
            return GoldenLine(
                text: String(line), model: fields[0], animation: fields[1], time: fields[2], bone: fields[3],
                values: try fields[4...].map { try #require(Float($0)) })
        }
    }
}
