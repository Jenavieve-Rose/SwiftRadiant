// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantTech3Compiler

/// The `PRT1` reader and writer (`LoadPortals`, `WritePortalFile`).
@Suite("Portal file")
struct PortalFileTests {
    /// Two clusters joined by one square portal, then one face.
    static let twoRooms =
        "PRT1\n2\n1\n1\n" + "4 0 1 0 (64 0 0 ) (64 64 0 ) (64 64 64 ) (64 0 64 ) \n"
        + "3 1 (0 0 0 ) (0 1.500000 0 ) (0 0 -2.250000 ) \n"

    /// Reads a text.
    ///
    /// - Parameter text: The text.
    /// - Returns: The file.
    /// - Throws: ``MalformedDataError`` as the reader throws it.
    func read(_ text: String) throws(MalformedDataError) -> PortalFile {
        try PortalFile(bytes: Array(text.utf8), file: "test.prt")
    }

    /// Returns the reason the reader gives for a text.
    ///
    /// - Parameter text: The text.
    /// - Returns: The error's reason, or `nil` when the text reads.
    func failure(_ text: String) -> String? {
        do {
            _ = try read(text)
            return nil
        } catch {
            return error.reason
        }
    }

    @Test("A portal file reads its counts, clusters, hint flags and points")
    func reads() throws {
        let file = try read(Self.twoRooms)
        #expect(file.clusterCount == 2)
        #expect(file.portals.count == 1)
        #expect(file.portals[0].frontCluster == 0)
        #expect(file.portals[0].backCluster == 1)
        #expect(!file.portals[0].isHint)
        #expect(file.portals[0].points[1] == SIMD3(64, 64, 0))
        #expect(file.faces == [PortalFile.Face(points: [.zero, SIMD3(0, 1.5, 0), SIMD3(0, 0, -2.25)], cluster: 1)])
    }

    @Test("Writing a file gives the text the BSP stage writes, which reads back the same")
    func writes() throws {
        let file = try read(Self.twoRooms)
        #expect(file.text == Self.twoRooms)
        #expect(try read(file.text) == file)
    }

    @Test("Coordinates print as whole numbers within 0.001 of one, else as %f")
    func numbers() {
        #expect(PortalFile.number(4241.281738) == "4241.281738 ")
        #expect(PortalFile.number(-0.0004) == "0 ")
        #expect(PortalFile.number(15.9995) == "16 ")
        #expect(PortalFile.number(-2.5) == "-2.500000 ")
        #expect(PortalFile.number(0.1) == "0.100000 ")
    }

    @Test("Integers read as %i reads them, and white space between words may be any")
    func scanf() throws {
        let file = try read("PRT1 0x2 01\t0\n4 0 1 1 (0 0 0)(0 8 0 )\n( 0 8 8 ) (0 0 8 )")
        #expect(file.clusterCount == 2)
        #expect(file.portals.count == 1)
        #expect(file.portals[0].isHint)
        #expect(file.portals[0].points[3] == SIMD3(0, 0, 8))
    }

    @Test(
        "Bad text throws where LoadPortals stops",
        arguments: [
            ("", "LoadPortals: failed to read header"),
            ("PRT1\n2\n1", "LoadPortals: failed to read header"),
            ("PRT2\n2\n0\n0\n", "LoadPortals: not a portal file"),
            ("PRT1\n2\n1\n0\n4 0", "LoadPortals: reading portal 0"),
            ("PRT1\n2\n1\n0\n65 0 1 0", "LoadPortals: portal 0 has too many points"),
            ("PRT1\n2\n1\n0\n4 0 2 0", "LoadPortals: reading portal 0"),
            ("PRT1\n2\n1\n0\n4 -1 1 0", "LoadPortals: reading portal 0"),
            ("PRT1\n2\n1\n0\n4 0 1 x", "LoadPortals: reading hint state"),
            ("PRT1\n2\n1\n0\n3 0 1 0 (0 0 0 ) (0 1 0 ) 0 0 1 )", "LoadPortals: reading portal 0"),
            ("PRT1\n2\n1\n0\n3 0 1 0 (0 0 0 ) (0 1 0 ) (0 0 x )", "LoadPortals: reading portal 0"),
            ("PRT1\n2\n0\n1\n3 0 (0 0 0 ) (0 1 0 )", "LoadPortals: reading face 0"),
        ])
    func errors(text: String, reason: String) {
        #expect(failure(text) == reason)
    }

    @Test("Limits LoadPortals checks, or would overrun without checking, throw")
    func limits() {
        let square = [SIMD3<Float>(0, 0, 0), SIMD3(0, 8, 0), SIMD3(0, 8, 8), SIMD3(0, 0, 8)]
        let crowded = PortalFile(
            clusterCount: 2,
            portals: Array(repeating: .init(points: square, frontCluster: 0, backCluster: 1), count: 129))
        #expect(throws: MalformedDataError.self) { try crowded.validate(file: "test.prt") }
        let line = PortalFile(
            clusterCount: 2, portals: [.init(points: Array(square.prefix(2)), frontCluster: 0, backCluster: 1)])
        #expect(throws: MalformedDataError.self) { try line.validate(file: "test.prt") }
        let outside = PortalFile(clusterCount: 2, portals: [.init(points: square, frontCluster: 0, backCluster: 2)])
        #expect(throws: MalformedDataError.self) { try outside.validate(file: "test.prt") }
        #expect(failure("PRT1\n2\n1\n0\n2 0 1 0 (0 0 0 ) (0 1 0 )") == "portal has 2 points")
    }
}
