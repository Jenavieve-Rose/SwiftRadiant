// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// Curves as other editors or damaged files have them (5.3).
@MainActor
@Suite("Curves from other editors")
struct OddCurveTests {
    /// Opens a map with a flat curve, which is selected.
    ///
    /// - Parameters:
    ///   - size: How many columns and rows it has.
    ///   - shift: How far it is from the middle of the map, along each axis.
    ///   - words: What its header says after the numbers.
    /// - Returns: The map's tools.
    /// - Throws: An error when it can't be read.
    private func open(_ size: SIMD2<Int> = [3, 3], shift: Double = 0, words: String = "") throws -> EditorTools {
        let columns = (0..<size.x).map { column in
            let points = (0..<size.y).map { row in
                "( \(shift + Double(column) * 32) \(shift + Double(row) * 32) \(shift) \(column) \(row) )"
            }
            return "( \(points.joined(separator: " ")) )"
        }
        let curve = """
            // the wave
            {
            patchDef2
            {
            test/wave
            ( \(size.x) \(size.y) 0 0 0 \(words) )
            (
            \(columns.joined(separator: "\n"))
            )
            }
            }
            """
        let tools = try IssueTests.open(.fakk2, [curve])
        tools.session.selection = Set(try #require(tools.session.document.world).primitives.map(\.id))
        return tools
    }

    /// Every command that changes a curve.
    private static let commands: [(name: String, run: @MainActor (EditorTools) -> Void)] = [
        ("Cap", { $0.capPatches(.ends) }), ("Thicken", { $0.thickenPatches(by: 8, closesEdges: true) }),
        ("Insert Columns", { $0.insertPoints(.columns) }), ("Insert Rows", { $0.insertPoints(.rows) }),
        ("Remove Columns", { $0.removePoints(.columns) }), ("Remove Rows", { $0.removePoints(.rows) }),
        ("Turn Inside Out", { $0.turnPatchesInsideOut() }), ("Fit Texture", { $0.fitTexture() }),
        (
            "Bend",
            { tools in
                tools.tool = .bend
                tools.beginBend(.y, at: .flat(.front, [64, 0]))
                tools.drag(to: .flat(.front, [64, 64]))
                tools.release()
            }
        ),
        (
            "Move Vertices",
            { tools in
                tools.tool = .vertices
                tools.chosenHandles = Set(tools.cornerHandles.prefix(1))
                tools.nudge(by: [0, 0, 8])
            }
        ),
    ]

    @Test("A curve keeps its comment and the words that only another editor knows")
    func comments() throws {
        for command in Self.commands where !["Cap", "Remove Columns", "Remove Rows"].contains(command.name) {
            let tools = try open(words: "wobble 5")
            let before = tools.session.document.bytes
            command.run(tools)
            let after = String(decoding: tools.session.document.bytes, as: UTF8.self)
            #expect(tools.session.document.bytes != before, "\(command.name)")
            #expect(after.contains("// the wave") && after.contains("wobble 5"), "\(command.name): \(after)")
        }
    }

    @Test(
        "A curve that no compiler reads is named, and commands leave it as it is",
        arguments: [SIMD2(0, 0), [0, 3], [3, 0], [1, 1], [2, 2], [4, 4], [3, 4], [5, 33]])
    func sizes(size: SIMD2<Int>) async throws {
        for command in Self.commands where command.name != "Move Vertices" {
            let tools = try open(size)
            let before = tools.session.document.bytes
            command.run(tools)
            #expect(tools.session.document.bytes == before, "\(command.name)")
            if !["Bend", "Fit Texture"].contains(command.name) {
                #expect(tools.refusal == .shapes(.brokenPatch), "\(command.name)")
            }
        }
        let tools = try open(size)
        tools.tool = .vertices
        #expect(tools.cornerHandles.count == size.x * size.y)
        let found = try await IssueTests.issues(tools)
        #expect(found.map(\.kind) == [.unbuildable])
        #expect(found.map(\.text) == ["A patch of \(size.x) × \(size.y) points"])
        tools.fix(found)
        #expect(try await IssueTests.issues(tools).isEmpty)
    }

    @Test("Points as far out as a number goes can be shown", arguments: [1e18, 1e19, -1e30, 1e300])
    func farAway(shift: Double) throws {
        let tools = try open(shift: shift)
        tools.tool = .vertices
        // So far out, the points of the curve are all at one place.
        #expect(tools.cornerHandles.count == 1)
    }

    @Test("A light value beyond every number is the largest there is")
    func hugeValue() throws {
        let tools = try IssueTests.open(.quake2)
        let brush = try #require(tools.session.document.world?.brushes.first)
        tools.session.faces = [MapFaceID(brush: brush.id, index: 0)]
        tools.setSetting(.light, to: 1e30)
        #expect(tools.session.document.world?.brushes.first?.faces[0].flags?.value == .max)
    }
}
