// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEntities
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// What the issue list finds, and that a fix clears it without making another (T5.2).
@MainActor
@Suite("Issues")
struct IssueTests {
    /// The text of a brush from `low` to `high`.
    ///
    /// - Parameters:
    ///   - low: Its lowest corner.
    ///   - high: Its highest corner.
    ///   - lean: How far the top of the wall at the highest x leans out.
    ///   - texture: The texture of all its walls.
    /// - Returns: The brush.
    static func brush(
        _ low: SIMD3<Double> = .zero, _ high: SIMD3<Double> = [64, 64, 64], lean: Double = 0, texture: String = "wall"
    ) -> String {
        let end = "\(texture) 0 0 0 1 1 0 0 0"
        return """
            {
            ( \(low.x) \(high.y) \(high.z) ) ( \(high.x) \(high.y) \(high.z) ) ( \(high.x) \(low.y) \(high.z) ) \(end)
            ( \(high.x) \(low.y) \(low.z) ) ( \(high.x) \(high.y) \(low.z) ) ( \(low.x) \(high.y) \(low.z) ) \(end)
            ( \(high.x + lean) \(low.y) \(high.z) ) ( \(high.x + lean) \(high.y) \(high.z) ) \
            ( \(high.x) \(high.y) \(low.z) ) \(end)
            ( \(low.x) \(high.y) \(low.z) ) ( \(low.x) \(high.y) \(high.z) ) ( \(low.x) \(low.y) \(high.z) ) \(end)
            ( \(high.x) \(high.y) \(low.z) ) ( \(high.x) \(high.y) \(high.z) ) ( \(low.x) \(high.y) \(high.z) ) \(end)
            ( \(low.x) \(low.y) \(high.z) ) ( \(high.x) \(low.y) \(high.z) ) ( \(high.x) \(low.y) \(low.z) ) \(end)
            }
            """
    }

    /// An entity that a player starts at.
    static let start = "{\n\"classname\" \"info_player_start\"\n\"origin\" \"32 32 128\"\n}"

    /// Opens a map.
    ///
    /// - Parameters:
    ///   - game: The game.
    ///   - brushes: The world's brushes.
    ///   - entities: The other entities.
    /// - Returns: Its tools.
    /// - Throws: An error when it can't be read.
    static func open(
        _ game: GameID = .quake3, _ brushes: [String] = [brush()], entities: [String] = [start]
    ) throws -> EditorTools {
        let text = "{\n\"classname\" \"worldspawn\"\n\(brushes.joined(separator: "\n"))\n}\n"
        let profile = GameProfile.profile(for: game)
        let bytes = Array((text + entities.joined(separator: "\n") + "\n").utf8)
        let session = EditorSession(profile: profile)
        let map = try MapDocument(bytes: bytes, file: "issues.map", dialect: profile.map)
        try session.edit("Open") { document throws(MapEditError) in document = map }
        return EditorTools(session: session)
    }

    /// Reads the kinds of entities that a game's bundled file describes.
    ///
    /// - Parameter name: The file.
    /// - Returns: The kinds.
    /// - Throws: An error when the file is missing.
    static func catalog(_ name: String) throws -> EntityCatalog {
        EntityCatalog([try BundledEntities.file(named: name)])
    }

    /// Looks for issues in a map from the start.
    ///
    /// - Parameters:
    ///   - tools: The map's tools.
    ///   - missing: The textures that the game doesn't have.
    /// - Returns: The issues.
    /// - Throws: An error when the entities' descriptions are missing.
    static func issues(_ tools: EditorTools, missing: Set<String> = []) async throws -> [MapIssue] {
        var checker = IssueChecker()
        let facts = IssueFacts(
            catalog: try catalog(tools.session.profile.id.rawValue),
            missingTextures: missing, slidWalls: tools.slidWalls())
        return await checker.check(tools.session.document, facts: facts)
    }

    /// Fixes all issues of a map, which are of one kind, in one step.
    ///
    /// - Parameters:
    ///   - tools: The map's tools.
    ///   - kind: The kind.
    ///   - count: How many there are.
    ///   - sourceLocation: Where the test asks.
    /// - Throws: An error when they can't be looked for.
    private func expectFix(
        _ tools: EditorTools, _ kind: MapIssue.Kind, count: Int = 1,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let before = tools.session.document.bytes
        let found = try await Self.issues(tools)
        #expect(found.map(\.kind) == Array(repeating: kind, count: count), sourceLocation: sourceLocation)
        #expect(kind.fixTitle != nil, sourceLocation: sourceLocation)
        tools.fix(found)
        #expect(try await Self.issues(tools).isEmpty, sourceLocation: sourceLocation)
        #expect(tools.session.undoName == (count == 1 ? "Fix Issue" : "Fix Issues"), sourceLocation: sourceLocation)
        tools.session.undo()
        #expect(tools.session.document.bytes == before, sourceLocation: sourceLocation)
        #expect(try await Self.issues(tools) == found, "Undo brings them back", sourceLocation: sourceLocation)
    }

    @Test("A sound map has no issues, in any of the games", arguments: [GameID.quake, .quake2, .quake3, .fakk2])
    func none(game: GameID) async throws {
        #expect(try await Self.issues(Self.open(game)).isEmpty)
        // A new map isn't told off for being empty.
        #expect(try await Self.issues(Self.open(game, [], entities: [])).isEmpty)
    }

    @Test("A wall that the compiler straightens is moved there")
    func straightenedWall() async throws {
        let tools = try Self.open(.quake3, [Self.brush([0, 0, 1024], [64, 64, 1088], lean: 0.25)])
        let issue = try #require(try await Self.issues(tools).first)
        let brush = try #require(tools.session.document.world?.brushes.first)
        #expect(issue.objects == [brush.id])
        #expect(issue.text == "A wall moves 4.25 units", "\(issue.text)")
        try await expectFix(tools, .movedWall)
        tools.session.redo()
        let points = try #require(tools.session.document.world?.brushes.first).faces[2].points
        #expect(points.first.x == points.second.x && points.second.x == points.third.x)
        // The other games' compiler leaves such a wall alone.
        #expect(try await Self.issues(Self.open(.quake, [Self.brush([0, 0, 1024], [64, 64, 1088])])).isEmpty)
    }

    @Test("Walls between whole units go where the compiler drops the fraction", arguments: [GameID.quake, .quake2])
    func fractionalWall(game: GameID) async throws {
        let tools = try Self.open(game, [Self.brush(.zero, [64.5, 64, 64])])
        try await expectFix(tools, .movedWall)
        tools.session.redo()
        let points = try #require(tools.session.document.world?.brushes.first).faces[2].points
        #expect([64, 65].contains(points.first.x) && points.second.x == points.first.x)
        #expect(try await Self.issues(Self.open(.quake3, [Self.brush(.zero, [64.5, 64, 64])])).isEmpty)
    }

    @Test("A brush that is too small for whole units stays as it is, and the reason is given")
    func tooSmall() async throws {
        let tools = try Self.open(.quake, [Self.brush([0.25, 0, 0], [0.5, 64, 64])])
        let (found, step) = (try await Self.issues(tools), tools.session.undoName)
        #expect(found.map(\.kind) == [.movedWall])
        tools.fix(found)
        #expect(tools.refusal == .tooSmall && tools.session.undoName == step)
    }

    @Test("Brushes that can't be built go, with the entity that has no other")
    func unbuildable() async throws {
        let flat = Self.brush([0, 0, 0], [64, 64, 0])
        try await expectFix(try Self.open(.quake3, [Self.brush(), flat]), .unbuildable)
        let door = "{\n\"classname\" \"func_door\"\n\(flat)\n}"
        try await expectFix(try Self.open(.quake3, entities: [Self.start, door]), .unbuildable)
    }

    @Test("The same brush twice loses the second, unless they differ in texture or belong to different entities")
    func duplicates() async throws {
        let (one, other) = (Self.brush(), Self.brush([64, 0, 0], [128, 64, 64]))
        try await expectFix(try Self.open(.quake3, [one, other, one, one]), .duplicate, count: 2)
        #expect(try await Self.issues(Self.open(.quake3, [one, Self.brush(texture: "clip")])).isEmpty)
        let door = "{\n\"classname\" \"func_door\"\n\(one)\n}"
        #expect(try await Self.issues(Self.open(.quake3, [one], entities: [Self.start, door])).isEmpty)
    }

    @Test("A texture or a model that the game doesn't have is named once, with everything that uses it")
    func missingFiles() async throws {
        let odd = Self.brush([64, 0, 0], [128, 64, 64], texture: "base/Odd")
        let tools = try Self.open(
            .quake3, [Self.brush(), odd, Self.brush([128, 0, 0], [192, 64, 64], texture: "BASE/odd")])
        let found = try await Self.issues(tools, missing: ["base/odd"])
        #expect(found.map(\.kind) == [.missingTexture] && found[0].objects.count == 2)
        #expect(found[0].kind.fixTitle == nil && found[0].text == "base/Odd")
    }

    @Test("A texture that slid in a quarter turn is named until the wall changes, and is aligned again")
    func slidTexture() async throws {
        let tools = try Self.open(.quake3)
        let world = try #require(tools.session.document.world)
        try tools.session.edit("Slope") { document throws(MapEditError) in
            try document.updatePrimitives([world.primitives[0].id]) { primitive throws(MapEditError) in
                guard case .brush(var brush) = primitive else { return }
                // The east and west walls now face x and y alike.
                brush.faces[2].points = MapPlanePoints([64, 0, 64], [0, 64, 64], [0, 64, 0])
                brush.faces[3].points = MapPlanePoints([0, 0, 0], [0, 0, 64], [32, -32, 64])
                primitive = .brush(brush)
            }
        }
        #expect(try await Self.issues(tools).isEmpty)
        tools.session.selectAll()
        tools.apply(.turn(.z, degrees: 90, about: .zero), named: "Rotate")
        #expect(try await Self.issues(tools).map(\.text) == ["wall", "wall"])
        try await expectFix(tools, .slidTexture, count: 2)
        // Moving the brush holds the texture where it slid to. Placing it by hand settles the matter, until Undo.
        tools.apply(.move(by: [64, 0, 0]), named: "Move")
        #expect(try await Self.issues(tools).count == 2)
        tools.fitTexture(times: [2, 2])
        #expect(try await Self.issues(tools).isEmpty)
        tools.apply(.move(by: [64, 0, 0]), named: "Move")
        #expect(try await Self.issues(tools).isEmpty)
        for count in [0, 2, 2, 0] {
            tools.session.undo()
            #expect(try await Self.issues(tools).count == count, "\(tools.session.undoName ?? "")")
        }
        // The turn was undone, so another change can't bring its walls back.
        tools.apply(.move(by: [8, 0, 0]), named: "Move")
        #expect(try await Self.issues(tools).isEmpty)
    }

    @Test("Entities are checked: their class, the keys they need, their brushes and their targets")
    func entities() async throws {
        let entity = { (pairs: String) in "{\n\(pairs)\n}" }
        let tools = try Self.open(
            .quake3,
            entities: [
                Self.start, entity("\"classname\" \"info_plyer_start\"\n\"origin\" \"0 0 0\""),
                entity("\"classname\" \"light\""), entity("\"classname\" \"func_door\""),
                entity("\"classname\" \"trigger_teleport\"\n\(Self.brush())"),
                entity("\"classname\" \"target_delay\"\n\"target\" \"light\""),
                entity("\"classname\" \"misc_model\"\n\"origin\" \"0 0 0\""),
                entity("\"classname\" \"target_delay\"\n\"origin\" \"0 0 0\"\n\"target\" \"Door1\""),
                entity(
                    "\"classname\" \"target_delay\"\n\"origin\" \"0 0 0\"\n\"target\" \"lamp\"\n\"targetname\" \"LAMP\""
                ),
            ])
        let found = try await Self.issues(tools)
        let texts = found.map { "\($0.kind): \($0.text)" }
        #expect(
            texts == [
                "unknownClass: info_plyer_start", "missingPart: func_door has no brushes",
                "missingPart: trigger_teleport has no target",
                "missingPart: misc_model has no model", "missingTarget: target_delay: target “Door1”",
            ])
        try await expectFix(
            try Self.open(
                .quake3,
                entities: [
                    Self.start, entity("\"classname\" \"target_delay\"\n\"origin\" \"0 0 0\"\n\"Target\" \"Door1\""),
                ]), .missingTarget)
        // A teleporter needs the key, so taking it away would only make another issue.
        let teleporter = "\"classname\" \"trigger_teleport\"\n\"target\" \"Door1\"\n\(Self.brush())"
        let hopeless = try await Self.issues(Self.open(entities: [Self.start, entity(teleporter)]))
        #expect(hopeless.map(\.kind) == [.missingTarget] && !hopeless[0].hasFix)
    }

    @Test("A map without a player start says so, and so does a group with nothing in it")
    func startAndGroups() async throws {
        #expect(try await Self.issues(Self.open(entities: [])).map(\.kind) == [.noStart])
        let group = """
            {
            "classname" "func_group"
            "_tb_type" "_tb_group"
            "_tb_name" "Old"
            "_tb_id" "1"
            }
            """
        try await expectFix(try Self.open(entities: [Self.start, group]), .emptyGroup)
    }

    @Test("After an edit only what changed is looked at, with the same result as from the start")
    func incremental() async throws {
        let tools = try Self.open(.quake2, [Self.brush(), Self.brush([64, 0, 0], [128, 64, 64])])
        var checker = IssueChecker()
        let facts = IssueFacts(catalog: try Self.catalog("quake2"))
        #expect(await checker.check(tools.session.document, facts: facts).isEmpty)
        #expect(checker.checkedCount == 2)
        let world = try #require(tools.session.document.world)
        try tools.session.edit("Move") { document throws(MapEditError) in
            try document.updatePrimitives([world.brushes[1].id]) { primitive throws(MapEditError) in
                guard case .brush(var brush) = primitive else { return }
                for index in brush.faces.indices {
                    brush.faces[index].points = brush.faces[index].points.map { $0 + 0.5 }
                }
                primitive = .brush(brush)
            }
        }
        let found = await checker.check(tools.session.document, facts: facts)
        #expect(checker.checkedCount == 1 && found.map(\.text) == ["6 walls move up to 0.5 units"])
        #expect(try await Self.issues(tools) == found)
        tools.session.undo()
        #expect(await checker.check(tools.session.document, facts: facts).isEmpty)
        #expect(checker.checkedCount == 1)
    }

    @Test("The last compile's leak comes first, also when its entity is gone")
    func leak() async throws {
        let tools = try Self.open()
        let start = try #require(tools.session.document.entities.last).id
        var checker = IssueChecker()
        var facts = IssueFacts(leak: .init(entity: start, isOutdated: false))
        var found = await checker.check(tools.session.document, facts: facts)
        #expect(found.first?.kind == .leak && found.first?.objects == [start])
        #expect(found.first?.text == "From info_player_start" && found.first?.hasFix == false)
        try tools.session.edit("Delete") { document throws(MapEditError) in try document.remove([start]) }
        facts.leak = .init(entity: start, isOutdated: true)
        found = await checker.check(tools.session.document, facts: facts)
        #expect(found.first?.text == "From an entity, before the last change")
        #expect(found.first?.objects == [])
    }

    @Test("What is in a locked layer isn't fixed")
    func lockedLayer() async throws {
        let tools = try Self.open(.quake, [Self.brush(.zero, [64.5, 64, 64])])
        let world = try #require(tools.session.document.world).id
        tools.session.setLocked(true, layer: world)
        let found = try await Self.issues(tools)
        #expect(found.count == 1 && !tools.canFix(found))
        let bytes = tools.session.document.bytes
        tools.fix(found)
        #expect(tools.session.document.bytes == bytes && tools.refusal == .untouchable)
    }
}
