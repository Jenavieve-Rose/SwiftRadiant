// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGames
import RadiantMap
import Testing

@testable import RadiantEditor

/// That the issue list and its fixes leave alone what the mapper wants to keep (T5.2).
@MainActor
@Suite("What fixes leave alone")
struct IssueRepairTests {
    /// Returns an entity that sets off another.
    ///
    /// - Parameter pairs: Its keys besides the class and the place, as the map has them.
    /// - Returns: The entity.
    private func relay(_ pairs: String) -> String {
        "{\n\"classname\" \"target_relay\"\n\"origin\" \"0 0 0\"\n\(pairs)\n}"
    }

    /// Returns a layer or a group, as TrenchBroom writes it.
    ///
    /// - Parameters:
    ///   - kind: `layer` or `group`.
    ///   - brushes: The brushes in it.
    /// - Returns: The entity.
    private func container(_ kind: String, _ brushes: [String] = []) -> String {
        """
        {
        "classname" "func_group"
        "_tb_type" "_tb_\(kind)"
        "_tb_name" "Mine"
        "_tb_id" "1"
        \(brushes.joined(separator: "\n"))
        }
        """
    }

    @Test("Of two equal brushes the one in a hidden layer is the spare one, wherever it is in the file")
    func hiddenDuplicate() async throws {
        let brush = IssueTests.brush()
        let tools = try IssueTests.open(
            .quake3, [brush], entities: [IssueTests.start, container("layer", [brush])])
        let document = tools.session.document
        let world = try #require(document.world)
        let layer = try #require(document.entities.last)
        #expect(try await IssueTests.issues(tools).map(\.objects) == [[layer.primitives[0].id]])
        tools.session.setHidden(true, layer: world.id)
        let found = try await IssueTests.issues(tools)
        #expect(found.map(\.kind) == [.duplicate] && found.map(\.objects) == [[world.primitives[0].id]])
        // The one that is seen stays, and the reason is given.
        let bytes = tools.session.document.bytes
        tools.fix(found)
        #expect(tools.session.document.bytes == bytes && tools.refusal == .untouchable)
    }

    @Test("Two equal brushes of which one is detail are named, and which one goes is for the mapper to say")
    func duplicateWithFlags() async throws {
        let brush = IssueTests.brush()
        let detail = brush.replacing("1 1 0 0 0", with: "1 1 134217728 0 0")
        let tools = try IssueTests.open(.quake3, [brush, detail])
        let found = try await IssueTests.issues(tools)
        #expect(found.map(\.kind) == [.duplicate] && found.allSatisfy { !$0.hasFix })
    }

    @Test("Fixing something else leaves an empty group there")
    func emptyGroupStays() async throws {
        let tools = try IssueTests.open(
            .quake3, entities: [IssueTests.start, container("group"), relay("\"target\" \"gone\"")])
        let found = try await IssueTests.issues(tools)
        #expect(found.map(\.kind) == [.missingTarget, .emptyGroup])
        tools.fix([found[0]])
        #expect(try await IssueTests.issues(tools).map(\.kind) == [.emptyGroup])
    }

    @Test("A key that an entity has twice is one issue, and a fix can't take the good one with it")
    func repeatedKeys() async throws {
        for second in ["there", "gone too"] {
            let tools = try IssueTests.open(
                .quake3,
                entities: [
                    IssueTests.start, relay("\"target\" \"gone\"\n\"target\" \"\(second)\""),
                    relay("\"targetname\" \"there\"\n\"target\" \"there\""),
                ])
            let found = try await IssueTests.issues(tools)
            #expect(found.map(\.text) == ["target_relay: target “gone”"], "\(second)")
            #expect(found.allSatisfy { !$0.hasFix })
        }
    }

    @Test("The place that is seen between rounds is no player start", arguments: [GameID.quake2, .quake3])
    func intermission(game: GameID) async throws {
        let place = IssueTests.start.replacing("info_player_start", with: "info_player_intermission")
        #expect(try await IssueTests.issues(IssueTests.open(game, entities: [place])).map(\.kind) == [.noStart])
        let match = IssueTests.start.replacing("info_player_start", with: "info_player_deathmatch")
        #expect(try await IssueTests.issues(IssueTests.open(game, entities: [place, match])).isEmpty)
    }
}
