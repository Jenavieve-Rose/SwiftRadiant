// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SortPortals and PComp, id's q3map/vis.c, with the Visual C++ 6 qsort's order for ties
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantTech3Compiler

/// The order the portals are flowed in, ties included.
///
/// `PComp` compares only how many clusters each portal might see, so equal counts stay as the sort leaves them,
/// and a flow reads the finished rows of the portals before it: the tie order changes the output. The expected
/// orders and lump hashes come from id's C code built with the Visual C++ 6 runtime's quicksort, on the same
/// portal files, with the far plane off; the grids give different bytes with a stable sort.
@Suite("Vis portal order")
struct PortalOrderTests {
    /// FNV-1a over a lump's bytes, to pin a lump in a line.
    ///
    /// - Parameter bytes: The lump.
    /// - Returns: The 64-bit hash.
    static func hash(_ bytes: [UInt8]) -> UInt64 {
        bytes.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
    }

    /// Compiles with one flow and window, the separator cache as the flow's compiler had it.
    ///
    /// - Parameters:
    ///   - file: The portals.
    ///   - flow: `.passagePortal` (newq3map, cache on) or `.portal` (q3map.exe, cache off).
    ///   - window: The window.
    /// - Returns: The lump's hash.
    /// - Throws: When the file is rejected.
    static func lumpHash(
        _ file: PortalFile, flow: VisibilityCompiler.Options.Flow, window: Int
    ) async throws -> UInt64 {
        var options = VisibilityCompiler.Options(flow: flow, window: window)
        options.cachesSeparators = flow == .passagePortal
        return hash(try await VisibilityCompiler.compile(file, options: options).lumpBytes)
    }

    @Test(
        "Ties keep the order the Visual C++ 6 qsort leaves",
        arguments: [
            (
                [5, 2, 5, 2, 5, 2, 5, 2, 5, 2, 5, 2, 3, 3, 3, 3],
                [7, 1, 3, 11, 5, 9, 15, 13, 14, 12, 4, 10, 6, 2, 0, 8]
            ),
            ([1, 1, 1], [1, 2, 0]),
            (Array(repeating: 4, count: 20), [10] + Array(1...9) + [0] + Array(11...19)),
        ])
    func ties(counts: [Int], order: [Int]) {
        #expect(VisibilityCompiler.flowOrder(counts: counts) == order)
    }

    @Test(
        "Grids of rooms, full of ties, give the C code's bytes at any window",
        arguments: [
            (7, VisibilityCompiler.Options.Flow.passagePortal, 1, 0x0D15_3243_5AA9_5BB6 as UInt64),
            (7, .passagePortal, 32, 0xCCB5_E36C_AED6_952B),
            (7, .passagePortal, 64, 0xB857_41C4_A92C_443F),
            (7, .portal, 1, 0xB8F5_CA3A_C34C_D8C6),
            (7, .portal, 32, 0x270B_5438_1033_0220),
            (7, .portal, 64, 0x544C_1EC6_9DD2_93E9),
            (10, .passagePortal, 1, 0x78C2_CCF1_0848_1D11),
            (10, .passagePortal, 32, 0x8658_D6BC_F57E_0F85),
            (10, .passagePortal, 64, 0x203F_D648_BB53_EF62),
            (10, .portal, 1, 0x47EF_D9A1_5172_B338),
            (10, .portal, 32, 0xCB1F_C02E_9D61_A02F),
            (10, .portal, 64, 0xFADE_B517_72C8_7987),
            (14, .passagePortal, 1, 0x0A1B_0B07_F3E5_6512),
            (14, .passagePortal, 32, 0xA20D_6499_D6F6_BFB4),
            (14, .passagePortal, 64, 0xE089_5476_6969_0571),
            (14, .portal, 1, 0x2F44_4E1D_6B57_BC56),
            (14, .portal, 32, 0x1E07_C4D9_25B2_8894),
            (14, .portal, 64, 0xF7A7_CD73_BCE9_AE7A),
        ])
    func grid(size: Int, flow: VisibilityCompiler.Options.Flow, window: Int, expected: UInt64) async throws {
        let file = VisibilityDeterminismTests.grid(size: size)
        #expect(try await Self.lumpHash(file, flow: flow, window: window) == expected)
    }

    @Test(
        "Shipped example maps give the C code's bytes", MapSources.enabled,
        arguments: [
            ("autocamera", VisibilityCompiler.Options.Flow.passagePortal, 1, 0x9EC7_F037_B506_C051 as UInt64),
            ("autocamera", .passagePortal, 32, 0x7BF8_3F4F_119E_0499),
            ("autocamera", .passagePortal, 64, 0x2618_BC56_8822_395B),
            ("autocamera", .portal, 1, 0x9EDC_84D9_23E4_8E53),
            ("autocamera", .portal, 32, 0x7EDB_3C1B_5859_BA62),
            ("autocamera", .portal, 64, 0x601D_F3F9_3456_2056),
            ("sinkobject", .passagePortal, 1, 0xA404_A4F5_DFE5_19EA),
            ("sinkobject", .portal, 1, 0xFAD9_3280_AFB6_7B3C),
            ("vehicle", .passagePortal, 1, 0x807E_3B29_D798_102F),
        ])
    func example(name: String, flow: VisibilityCompiler.Options.Flow, window: Int, expected: UInt64) async throws {
        let bytes = try #require(MapSources.bytes(at: "example/\(name).prt"))
        let file = try PortalFile(bytes: bytes, file: name)
        #expect(try await Self.lumpHash(file, flow: flow, window: window) == expected)
    }
}
