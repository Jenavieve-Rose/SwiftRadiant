// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: main, id's q3map/bsp.c

import Foundation
import RadiantTech3Compiler
import RadiantTestSupport
import Testing

/// TC.5: a compile gives the same bytes every time and on any number of cores.
@Suite("Compiles are deterministic (TC.5)", .serialized, MapSources.enabled, RetailData.enabled)
struct OracleDeterminismTests {
    @Test(
        "Compiling twice, and on one core and on all, gives byte-identical BSPs (fast vis)",
        .tags(.long), LongTests.enabled, arguments: ["homes2evil", "swamp1"])
    func identical(name: String) async throws {
        var options = OracleCompiles.source(name).options
        options.vis = .fast
        let first = try await OracleCompiles.compile(name, options: options).bsp.bytes()
        let second = try await OracleCompiles.compile(name, options: options).bsp.bytes()
        options.concurrency = 1
        let serial = try await OracleCompiles.compile(name, options: options).bsp.bytes()
        print("\(name) TC.5: \(first.count) bytes; twice equal \(first == second); one core equal \(first == serial)")
        #expect(first == second)
        #expect(first == serial)
    }
}
