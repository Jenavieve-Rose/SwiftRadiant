// SPDX-License-Identifier: GPL-2.0-or-later
import Testing

@testable import RadiantMap
@testable import RadiantTech3Compiler

/// How the compiler picks vis's far plane from the switches and the worldspawn.
@Suite("Map compiler far plane")
struct MapCompilerFarplaneTests {
    /// Returns the far plane for a worldspawn's keys and switches.
    ///
    /// - Parameters:
    ///   - keys: The worldspawn's extra keys.
    ///   - forced: `-farplane`, or `nil`.
    ///   - off: `-nofarplane`.
    /// - Returns: The far plane.
    /// - Throws: When the map text doesn't parse.
    func farplane(_ keys: [(String, String)], forced: Float? = nil, off: Bool = false) throws -> Float? {
        let pairs = keys.map { "\"\($0.0)\" \"\($0.1)\"\n" }.joined()
        let text = "{\n\"classname\" \"worldspawn\"\n\(pairs)}\n"
        let document = try MapDocument(bytes: Array(text.utf8), file: "far.map")
        var options = MapCompileOptions()
        options.farplane = forced
        options.noFarplane = off
        return MapCompiler.farplane(of: document, options: options)
    }

    /// `farplane_cull` as the game documents it, the owner's fix: Ritual's compiler reads it the other way.
    @Test("The worldspawn's farplane key gives the far plane unless farplane_cull is 0")
    func worldspawn() throws {
        #expect(try farplane([]) == nil)
        #expect(try farplane([("farplane", "1800")]) == 1800)
        #expect(try farplane([("farplane", "0")]) == nil)
        #expect(try farplane([("farplane", "300"), ("farplane_cull", "0")]) == nil)
        #expect(try farplane([("farplane", "300"), ("farplane_cull", "1")]) == 300)
        #expect(try farplane([("farplane", "300"), ("farplane_cull", "2")]) == 300)
    }

    @Test("-farplane overrides the keys and -nofarplane turns it off")
    func switches() throws {
        #expect(try farplane([("farplane", "900")], forced: 300) == 300)
        #expect(try farplane([("farplane", "300"), ("farplane_cull", "0")], forced: 500) == 500)
        #expect(try farplane([], forced: 300) == 300)
        #expect(try farplane([("farplane", "300")], off: true) == nil)
        #expect(try farplane([], forced: 300, off: true) == nil)
    }
}
