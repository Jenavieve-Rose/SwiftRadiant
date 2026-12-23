// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `testMalformedModelsAreRefused` in the reference's `tests/unit/ModelTests.cpp`
import RadiantFoundation
import Testing

@testable import RadiantModels

/// Malformed SKB, SKA and TAN files are refused with ``MalformedDataError`` (chunks 5.2 and 5.3).
@Suite("Malformed models")
struct ModelMalformedTests {
    private typealias Sample = ModelSampleFiles
    private typealias Offset = ModelSampleFiles.Offset

    /// Returns the error decoding bytes throws, or `nil` when they decode.
    private func failure(_ decode: () throws(MalformedDataError) -> Void) -> MalformedDataError? {
        do {
            try decode()
            return nil
        } catch { return error }
    }

    /// Returns the reason an SKB file is refused, or `nil` when it decodes.
    private func skbReason(_ bytes: [UInt8]) -> String? {
        failure { () throws(MalformedDataError) in _ = try SkeletalModel(bytes: bytes, file: "sample.skb") }?.reason
    }

    /// Returns the reason an SKA file is refused, or `nil` when it decodes.
    private func skaReason(_ bytes: [UInt8]) -> String? {
        failure { () throws(MalformedDataError) in _ = try SkeletalAnimation(bytes: bytes, file: "sample.ska") }?.reason
    }

    /// Returns the reason a TAN file is refused, or `nil` when it decodes.
    private func tanReason(_ bytes: [UInt8]) -> String? {
        failure { () throws(MalformedDataError) in _ = try TANModel(bytes: bytes, file: "sample.tan") }?.reason
    }

    @Test("The sample files decode, in every version")
    func samplesDecode() throws {
        for version: Int32 in 1...3 {
            let model = try SkeletalModel(bytes: Sample.skeletalModel(version: version), file: "sample.skb")
            #expect(model.bones.map(\.name) == ["root", "tag_child"])
            #expect(model.bones.map(\.parent) == [nil, 0])
            #expect(model.bones[1].isLeg == (version != 1))
            #expect(model.surfaces.first?.vertices.count == 3)
            let animation = try SkeletalAnimation(bytes: Sample.skeletalAnimation(version: version), file: "a.ska")
            #expect(animation.frames.count == 2 && animation.boneCount == 2 && animation.frameTime == 0.1)
            #expect(abs((animation.frames[0].bones[1].offset.x) - 10) < 1e-6)
        }
        let tan = try TANModel(bytes: Sample.tanModel(), file: "sample.tan")
        #expect(tan.frames.count == 2 && tan.tags.first?.name == "tag_barrel" && tan.surfaces.first?.vertexCount == 3)
    }

    @Test("Short files, wrong idents and wrong versions are refused")
    func headers() {
        #expect(skbReason([UInt8](repeating: 0, count: 256))?.contains("ident") == true)
        #expect(skaReason([UInt8](repeating: 0, count: 256))?.contains("ident") == true)
        #expect(tanReason([UInt8](repeating: 0, count: 256))?.contains("ident") == true)
        #expect(skbReason([UInt8](Sample.skeletalModel().prefix(91)))?.contains("shorter") == true)
        #expect(skaReason([UInt8](Sample.skeletalAnimation().prefix(107)))?.contains("shorter") == true)
        #expect(tanReason([UInt8](Sample.tanModel().prefix(175)))?.contains("shorter") == true)
        for version: Int32 in [0, 4] {
            #expect(
                skbReason(Sample.patched(Sample.skeletalModel(), version, at: Offset.version))
                    == "wrong version \(version)")
            #expect(
                skaReason(Sample.patched(Sample.skeletalAnimation(), version, at: Offset.version))
                    == "wrong version \(version)")
        }
        #expect(tanReason(Sample.patched(Sample.tanModel(), 3, at: Offset.version)) == "wrong version 3")
    }

    @Test("SKB counts over their limits, parents out of order and bad indexes are refused")
    func skeletalModelCounts() {
        let model = Sample.skeletalModel()
        #expect(skbReason(Sample.patched(model, 0, at: Offset.skbBoneCount))?.contains("bone count 0") == true)
        #expect(skbReason(Sample.patched(model, 200, at: Offset.skbBoneCount))?.contains("bone count 200") == true)
        #expect(skbReason(Sample.patched(model, 33, at: Offset.skbSurfaceCount))?.contains("surface count") == true)
        #expect(skbReason(Sample.patched(model, 1, at: 92 + 72)) == "bone 1 parent out of range")
        #expect(skbReason(Sample.patched(model, 3, at: Offset.skbSurface + 96)) == "triangle index out of range")
        #expect(
            skbReason(Sample.patched(model, 5000, at: Offset.skbSurface + 68))
                == "triangle or vertex count exceeds the limit")
        #expect(
            skbReason(Sample.patched(model, 0, at: Offset.skbSurface + 96 + 24 + 20)) == "vertex 0 weights out of range"
        )
        #expect(
            skbReason(Sample.patched(model, 2, at: Offset.skbSurface + 96 + 24 + 24))
                == "vertex weight bone out of range")
        #expect(skbReason([UInt8](model.dropLast(1)))?.contains("end offset") == true)
        var unterminated = model
        for index in 8..<72 { unterminated[index] = 0x41 }
        #expect(skbReason(unterminated) == "model name is not terminated")
    }

    @Test("SKA counts over their limits, bad frame times and missing frames are refused")
    func skeletalAnimationCounts() {
        let animation = Sample.skeletalAnimation()
        #expect(skaReason(Sample.patched(animation, 0, at: Offset.skaFrameCount))?.contains("frame count 0") == true)
        #expect(skaReason(Sample.patched(animation, 2049, at: Offset.skaFrameCount))?.contains("frame count") == true)
        #expect(skaReason(Sample.patched(animation, 101, at: Offset.skaBoneCount))?.contains("bone count 101") == true)
        #expect(skaReason(Sample.patched(animation, 0, at: Offset.skaFrameTime)) == "frame time is not positive")
        #expect(skaReason([UInt8](animation.dropLast(1))) == "frames out of range")
        #expect(skaReason(Sample.patched(animation, 2_000_000_000, at: Offset.skaFrameCount)) != nil)
    }

    @Test("TAN counts over their limits, inconsistent surfaces and bad indexes are refused")
    func tanCounts() {
        let model = Sample.tanModel()
        #expect(tanReason(Sample.patched(model, 0, at: Offset.tanFrameCount))?.contains("frame count 0") == true)
        #expect(tanReason(Sample.patched(model, 17, at: Offset.tanTagCount)) == "tag count exceeds the limit")
        #expect(tanReason(Sample.patched(model, 33, at: Offset.tanSurfaceCount)) == "surface count exceeds the limit")
        #expect(tanReason(Sample.patched(model, 100, at: Offset.tanEnd)) == "end offset out of range")
        #expect(tanReason([UInt8](model.dropLast(1))) == "end offset out of range")
        #expect(tanReason(Sample.patched(model, 3, at: Offset.tanSurface + 68)) == "has 3 frames, the model 2")
        #expect(tanReason(Sample.patched(model, 3, at: Offset.tanSurface + 104)) == "triangle index out of range")
        #expect(
            tanReason(Sample.patched(model, 1300, at: Offset.tanSurface + 72))
                == "vertex or triangle count exceeds the limit")
    }

    @Test("Errors name the file, the section and the offset of the bad value")
    func errorLocation() {
        let error = failure { () throws(MalformedDataError) in
            _ = try SkeletalModel(bytes: Sample.patched(Sample.skeletalModel(), 1, at: 92 + 72), file: "sample.skb")
        }
        #expect(
            error
                == MalformedDataError(
                    file: "sample.skb", section: "bones", offset: 92 + 72, reason: "bone 1 parent out of range"))
    }
}
