// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// The issue list: its rows, ignoring, and going to an issue (5.5c).
@MainActor
@Suite("The issue list")
struct IssueListTests {
    /// Returns a map's tools and the list of its issues: two duplicates and two missing targets.
    ///
    /// - Returns: The tools and the list.
    /// - Throws: An error when the map can't be read.
    private func open() async throws -> (tools: EditorTools, list: IssueList) {
        let relay = { (name: String) in
            "{\n\"classname\" \"target_relay\"\n\"origin\" \"0 0 0\"\n\"target\" \"\(name)\"\n}"
        }
        let one = IssueTests.brush()
        let tools = try IssueTests.open(
            .quake3, [one, one, one], entities: [IssueTests.start, relay("a"), relay("b")])
        let list = IssueList()
        #expect(!list.isReady)
        list.update(try await IssueTests.issues(tools))
        return (tools, list)
    }

    @Test("The rows are the kinds with their counts, the worst first, and what is in the open ones")
    func rows() async throws {
        let (_, list) = try await open()
        #expect(list.isReady && list.count == 4)
        #expect(
            list.rows.map(\.title) == [
                "Missing Targets", "target_relay: target “a”", "target_relay: target “b”",
                "Duplicate Brushes and Patches", "The same brush twice", "The same brush twice",
            ])
        #expect(list.rows.map(\.count) == [2, nil, nil, 2, nil, nil])
        list.setOpen(false, .missingTarget)
        #expect(list.rows.map(\.isOpen) == [false, true, nil, nil] && list.count == 4)
        // Many of a kind would push the others out of sight.
        let many = (0..<30).map { MapIssue(.movedWall, of: nil, part: "\($0)", text: "A wall moves") }
        list.update(many)
        #expect(list.rows.map(\.isOpen) == [false] && list.rows[0].count == 30)
        list.setOpen(true, .movedWall)
        #expect(list.rows.count == 31)
    }

    @Test("One issue or a whole kind can be ignored, and shown again")
    func ignoring() async throws {
        let (tools, list) = try await open()
        let first = try #require(list.issues(of: .missingTarget).first)
        list.ignore(first)
        #expect(list.count == 3 && list.ignoredCount == 1 && list.issues(of: .missingTarget).count == 1)
        list.ignore(.duplicate)
        #expect(list.count == 1 && list.ignoredCount == 3)
        // The next check finds them again, and they stay ignored.
        list.update(try await IssueTests.issues(tools))
        #expect(list.count == 1 && list.ignoredCount == 3)
        list.showIgnored()
        #expect(list.count == 4 && list.ignoredCount == 0)
    }

    @Test("Going to an issue selects what it is about, and opens the group that it is in")
    func going() async throws {
        let (tools, list) = try await open()
        let brushes = try #require(tools.session.document.world).primitives.map(\.id)
        tools.session.selection = [brushes[1], brushes[2]]
        tools.groupSelection()
        list.update(try await IssueTests.issues(tools))
        let group = try #require(tools.session.document.groups.first).id
        // The copies in the group are the same brush as the one outside.
        #expect(list.issues(of: .duplicate).map(\.objects) == [[brushes[1]], [brushes[2]]])
        tools.show(list.issues(of: .duplicate)[1])
        #expect(tools.session.selection == [brushes[2]] && tools.session.openGroup == group)
        tools.show(list.issues(of: .missingTarget)[0])
        #expect(tools.session.openGroup == nil)
        #expect(tools.session.selection == [tools.session.document.entities[2].id])
        // Of one wall, that wall is selected.
        tools.show(MapIssue(.slidTexture, of: brushes[0], face: 4, text: ""))
        #expect(tools.session.faces == [MapFaceID(brush: brushes[0], index: 4)])
    }
}
