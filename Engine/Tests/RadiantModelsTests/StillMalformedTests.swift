// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantModels

/// A damaged model file gives an error or a model, never a crash.
@Suite("Damaged still models")
struct StillMalformedTests {
    /// A format's name, sample and decoder.
    struct Format: Sendable, CustomTestStringConvertible {
        /// The extension.
        let testDescription: String
        /// A good file.
        let sample: [UInt8]
        /// The decoder.
        let decode: @Sendable ([UInt8]) throws(MalformedDataError) -> StillModel
    }

    /// Every format read from bytes.
    static let formats: [Format] = [
        Format(testDescription: "mdl", sample: StillSampleFiles.mdl()) { bytes throws(MalformedDataError) in
            try StillModel(mdl: bytes, file: "x.mdl")
        },
        Format(testDescription: "grouped mdl", sample: StillSampleFiles.mdl(isGrouped: true)) {
            bytes throws(MalformedDataError) in try StillModel(mdl: bytes, file: "x.mdl")
        },
        Format(testDescription: "md2", sample: StillSampleFiles.md2()) { bytes throws(MalformedDataError) in
            try StillModel(md2: bytes, file: "x.md2")
        },
        Format(testDescription: "md3", sample: StillSampleFiles.md3()) { bytes throws(MalformedDataError) in
            try StillModel(md3: bytes, file: "x.md3")
        },
        Format(testDescription: "bsp", sample: StillSampleFiles.bsp()) { bytes throws(MalformedDataError) in
            try StillModel(brushModel: bytes, file: "x.bsp")
        },
    ]

    /// Decodes, and checks that a model that comes out is sound.
    private static func check(_ bytes: [UInt8], as format: Format) {
        do {
            for surface in try format.decode(bytes).surfaces {
                #expect(surface.indices.count.isMultiple(of: 3))
                #expect(surface.indices.allSatisfy { $0 < surface.vertices.count })
            }
        } catch {
            #expect(!error.reason.isEmpty)
        }
    }

    @Test("Cut at every byte", arguments: formats)
    func cut(_ format: Format) {
        for length in 0..<format.sample.count {
            Self.check(Array(format.sample.prefix(length)), as: format)
        }
    }

    @Test("Each byte changed", arguments: formats)
    func changed(_ format: Format) {
        for index in format.sample.indices {
            for value: UInt8 in [0, 1, 0x7F, 0x80, 0xFF, format.sample[index] &+ 1] {
                var bytes = format.sample
                bytes[index] = value
                Self.check(bytes, as: format)
            }
        }
    }

    @Test("A wrong ident is refused", arguments: formats)
    func ident(_ format: Format) {
        var bytes = format.sample
        bytes[0] = 0
        #expect(throws: MalformedDataError.self) { try format.decode(bytes) }
    }
}
