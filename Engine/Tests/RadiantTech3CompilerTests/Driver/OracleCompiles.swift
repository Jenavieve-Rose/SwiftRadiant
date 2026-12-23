// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: main, id's q3map/bsp.c

import Foundation
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport

@testable import RadiantMap
@testable import RadiantTech3Compiler

/// The oracle maps compiled from Ritual's sources, once each per run, and the retail BSPs they are compared
/// with.
///
/// A full compile of an oracle takes tens of minutes (vis dominates), so the long tests of TC.3 and TC.4 share
/// one result per map.
actor OracleCompiles {
    /// The shared instance.
    static let shared = OracleCompiles()

    /// The sources: map name, the source file under the map sources, and the options Ritual compiled it with.
    ///
    /// swamp1's lightmaps match retail without extra sampling and homes2evil's with it (`LightOptions`).
    static func source(_ name: String) -> (path: String, options: MapCompileOptions) {
        var options = MapCompileOptions()
        if name == "swamp1" { options.extraSampling = false }
        // homes2evil was built by Ritual's older q3map.exe (the full flow without passages or the separator cache)
        // with `-farplane 3500`; it has no far plane key. Fast vis at 3499 misses 42 of retail's visible pairs and
        // at 3500 none; that flow at 3500 matches 3,198 of its 3,251 rows, where the passage flow matches 409.
        // swamp1 was built by newq3map's passage flow and reads its far plane, 1800, from its worldspawn.
        if name == "homes2evil" {
            options.farplane = 3500
            options.visMethod = .portals
        }
        // Diagnostics only: SWIFTRADIANT_ORACLE_VIS=fast stands in fast vis for the full vis that takes tens of
        // minutes, to try the light comparison; the vis test is then expected to fail.
        if ProcessInfo.processInfo.environment["SWIFTRADIANT_ORACLE_VIS"] == "fast" { options.vis = .fast }
        return (name == "swamp1" ? "swamp1/swamp1.bak" : "homes2evil/homes2evil.map", options)
    }

    /// The finished compiles by map name.
    private var results: [String: Task<MapCompileResult, any Error>] = [:]

    /// Compiles an oracle map with full vis and light, or returns the compile already made.
    ///
    /// - Parameter name: `swamp1` or `homes2evil`.
    /// - Returns: The compile.
    /// - Throws: When the sources or shaders are missing, or the compile fails.
    func full(_ name: String) async throws -> MapCompileResult {
        if let started = results[name] { return try await started.value }
        let options = Self.source(name).options
        let task = Task { try await Self.compile(name, options: options) }
        results[name] = task
        return try await task.value
    }

    /// Compiles an oracle map.
    ///
    /// - Parameters:
    ///   - name: `swamp1` or `homes2evil`.
    ///   - options: The switches.
    /// - Returns: The compile.
    /// - Throws: When the sources or shaders are missing, or the compile fails.
    static func compile(_ name: String, options: MapCompileOptions) async throws -> MapCompileResult {
        let (path, _) = source(name)
        guard let bytes = MapSources.bytes(at: path), let shaders = try GeometryTestData.shaders() else {
            throw MalformedDataError(file: name, offset: 0, reason: "no map sources")
        }
        let document = try MapDocument(bytes: bytes, file: path)
        let result = try await MapCompiler.compile(document: document, shaders: shaders, options: options, file: path)
        let timings = result.timings.map { "\($0.stage) \($0.duration)" }.joined(separator: ", ")
        print("\(name): compiled in \(timings) (vis window \(options.visWindow), \(options.concurrency) cores)")
        return result
    }

    /// Reads a retail oracle BSP.
    ///
    /// - Parameter name: The map's name.
    /// - Returns: The map.
    /// - Throws: When the file is missing or malformed.
    static func retail(_ name: String) throws -> BSPMap {
        guard let bytes = MapSources.bytes(at: "\(name).bsp") else {
            throw MalformedDataError(file: name, offset: 0, reason: "no retail BSP")
        }
        return try BSPMap(bytes: bytes, name: name)
    }

    /// Loads a compile's file as the engine reads it.
    ///
    /// - Parameters:
    ///   - result: The compile.
    ///   - name: The name for errors.
    /// - Returns: The map.
    /// - Throws: When the file doesn't load.
    static func loaded(_ result: MapCompileResult, name: String) throws -> BSPMap {
        try BSPMap(bytes: result.bsp.bytes(), name: name)
    }
}

extension SeededRandom {
    /// The next number in 0 up to 1.
    ///
    /// - Returns: A fraction.
    mutating func unit() -> Float { Float(next() >> 40) / Float(1 << 24) }

    /// The next index below a count.
    ///
    /// - Parameter count: The count.
    /// - Returns: An index.
    mutating func index(below count: Int) -> Int { Int(next() % UInt64(count)) }
}
