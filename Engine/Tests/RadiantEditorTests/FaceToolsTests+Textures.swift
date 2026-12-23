// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantEditor

extension FaceToolsTests {
    // MARK: Textures

    @Test("A texture goes on the selected face alone, or on every face of a selected brush", arguments: games)
    func applying(game: GameID) throws {
        let (tools, brushes) = try open(game)
        tools.session.faces = [MapFaceID(brush: brushes[0], index: Self.top)]
        tools.applyTexture("new")
        #expect(try textures(brushes[0], tools) == ["new"] + Array(repeating: "old", count: 5))
        #expect(tools.session.undoName == "Change Texture")
        tools.session.selection = [brushes[1]]
        tools.applyTexture("other")
        #expect(try textures(brushes[1], tools) == Array(repeating: "other", count: 6))
        #expect(tools.currentTexture == "other")
        #expect(tools.recentTextures == ["other", "new"])
    }

    @Test("With nothing selected a texture is only chosen, and the next new brush gets it")
    func choosing() throws {
        let (tools, _) = try open()
        let version = tools.session.version
        tools.applyTexture("new")
        #expect(tools.session.version == version && tools.currentTexture == "new")
        tools.beginDraw(at: .flat(.top, [200, 200]), on: nil, depth: 0...64, grid: 16)
        tools.drag(to: .flat(.top, [260, 260]))
        tools.release()
        let brush = try #require(tools.session.selection.first)
        #expect(try textures(brush, tools) == Array(repeating: "new", count: 6))
    }

    @Test("Where faces have flags of their own, a texture brings its own and keeps what was set by hand")
    func flagsOfTextures() throws {
        let (tools, brushes) = try open(.quake2)
        tools.session.selection = [brushes[0]]
        tools.setFlag(1 << 1, isOn: true)
        tools.applyTexture("lamp")
        let lit = try #require(try face(brushes[0], Self.top, tools).flags)
        #expect(lit == MapSurfaceFlags(contents: 1, surfaceFlags: 1 << 0 | 1 << 1, value: 300))
        // One face can't change what its whole brush is made of.
        tools.session.faces = [MapFaceID(brush: brushes[1], index: Self.top)]
        tools.applyTexture("lamp")
        #expect(try face(brushes[1], Self.top, tools).flags?.contents == 0)
    }

    @Test("Fit, Align and Reset change every chosen face in one step", arguments: games)
    func placing(game: GameID) throws {
        let (tools, brushes) = try open(game)
        tools.session.selection = [brushes[0]]
        tools.applyTexture("new")
        tools.fitTexture()
        #expect(tools.session.undoName == "Fit Texture")
        // 64 units of wall for 128 pixels of picture.
        #expect(FaceFacts(tools).numbers[.scaleX]?.value == 0.5)
        tools.setTexture(.shiftX, to: 9)
        tools.alignTexture(.left)
        #expect(tools.session.undoName == "Align Texture" && FaceFacts(tools).numbers[.shiftX]?.value == 0)
        tools.setTexture(.angle, to: 45)
        tools.resetTexture()
        let facts = FaceFacts(tools)
        #expect(facts.numbers[.angle]?.value == 0 && facts.numbers[.shiftY]?.value == 0)
        #expect(facts.numbers[.scaleX]?.value == tools.session.profile.textureScale)
    }

    @Test("A command that changes nothing is no step")
    func noStep() throws {
        let (tools, brushes) = try open()
        tools.session.selection = [brushes[0]]
        tools.setTexture(.shiftX, to: 0)
        tools.setTexture(.scaleX, to: 0)
        #expect(tools.session.undoName == "Add")
    }

    @Test("A texture with its placement can be copied to another face, and kept for later ones")
    func copying() throws {
        let (tools, brushes) = try open()
        let first = MapFaceID(brush: brushes[0], index: Self.top)
        tools.session.faces = [first]
        tools.applyTexture("new")
        tools.setTexture(.shiftX, to: 12)
        tools.setTexture(.scaleY, to: 2)
        tools.copyTexture(to: MapFaceID(brush: brushes[1], index: Self.east))
        let copied = try face(brushes[1], Self.east, tools)
        #expect(tools.session.undoName == "Copy Texture" && copied.texture == "new")
        #expect(copied.projection.value(of: .shiftX, pictureSize: [128, 128]) == 12)
        #expect(copied.projection.value(of: .scaleY, pictureSize: [128, 128]) == 2)
        #expect(tools.session.faces == [first])
        tools.keepTexture()
        tools.session.selection = [brushes[1]]
        tools.applyKeptTexture()
        #expect(try textures(brushes[1], tools) == Array(repeating: "new", count: 6))
        #expect(FaceFacts(tools).numbers[.shiftX]?.value == 12)
    }

    @Test("Replace changes one texture everywhere, or only in what is selected")
    func replacing() throws {
        let (tools, brushes) = try open()
        tools.session.selection = [brushes[1]]
        #expect(tools.replaceTexture("OLD", with: "new", inSelection: true) == 6)
        #expect(try textures(brushes[0], tools)[0] == "old")
        #expect(tools.replaceTexture("old", with: "new", inSelection: false) == 6)
        #expect(tools.session.undoName == "Replace Texture")
        #expect(tools.replaceTexture("old", with: "new", inSelection: false) == 0)
        #expect(tools.replaceTexture("new", with: "a\"b", inSelection: false) == nil, "A map can't hold the name")
        #expect(tools.replaceTexture("new", with: "new", inSelection: false) == 12)
        #expect(tools.session.undoName == "Replace Texture")
    }

    @Test("A face without flags gives another face those of its texture, and what the brush is made of stays")
    func copyingFlags() throws {
        /// Returns the text of a box whose faces end with some flags.
        func box(_ flags: String) -> String {
            """
            {
            ( 0 64 64 ) ( 64 64 64 ) ( 64 0 64 ) lamp 0 0 0 1 1\(flags)
            ( 64 0 0 ) ( 64 64 0 ) ( 0 64 0 ) lamp 0 0 0 1 1\(flags)
            ( 64 0 64 ) ( 64 64 64 ) ( 64 64 0 ) lamp 0 0 0 1 1\(flags)
            ( 0 64 0 ) ( 0 64 64 ) ( 0 0 64 ) lamp 0 0 0 1 1\(flags)
            ( 64 64 0 ) ( 64 64 64 ) ( 0 64 64 ) lamp 0 0 0 1 1\(flags)
            ( 0 0 64 ) ( 64 0 64 ) ( 64 0 0 ) lamp 0 0 0 1 1\(flags)
            }
            """
        }
        let text = "{\n\"classname\" \"worldspawn\"\n\(box(""))\n\(box(" 32 4 1"))\n}\n"
        for (game, expected) in [(GameID.quake2, (1, 300)), (.quake3, (0, 0))] {
            let (tools, _) = try open(game)
            let read = try MapDocument(
                bytes: Array(text.utf8), file: "a.map", dialect: GameProfile.profile(for: game).map)
            try tools.session.edit("Read") { document throws(MapEditError) in document = read }
            let brushes = try #require(read.world?.primitives.map(\.id))
            #expect(try face(brushes[0], Self.top, tools).flags == nil)
            tools.session.faces = [MapFaceID(brush: brushes[0], index: Self.top)]
            tools.copyTexture(to: MapFaceID(brush: brushes[1], index: Self.top))
            let flags = try face(brushes[1], Self.top, tools).flags
            #expect(
                flags
                    == MapSurfaceFlags(contents: 32, surfaceFlags: Int32(expected.0), value: Int32(expected.1)))
        }
    }

    // MARK: What a face has

    @Test("The facts say what the chosen faces share, and what differs")
    func facts() throws {
        let (tools, brushes) = try open()
        #expect(FaceFacts(tools).isEmpty)
        tools.session.selection = [brushes[0]]
        #expect(FaceFacts(tools).count == 6 && FaceFacts(tools).texture == .same("old"))
        tools.session.faces = [MapFaceID(brush: brushes[0], index: Self.top)]
        tools.applyTexture("new")
        tools.setTexture(.shiftX, to: 3)
        tools.session.selection = [brushes[0]]
        let facts = FaceFacts(tools)
        #expect(facts.texture == .mixed && facts.numbers[.shiftX] == .mixed && facts.numbers[.shiftY] == .same(0))
    }

    @Test("A shader game's face keeps only what differs from its shader")
    func parameters() throws {
        let (tools, brushes) = try open(.fakk2)
        tools.session.faces = [MapFaceID(brush: brushes[0], index: Self.top)]
        let (marks, metal): (UInt32, UInt32) = (1 << 5, 1 << 17)
        // The shader of "old" has nomarks.
        #expect(FaceFacts(tools).flags[marks] == .same(true) && FaceFacts(tools).flags[metal] == .same(false))
        tools.setFlag(marks, isOn: false)
        tools.setFlag(metal, isOn: true)
        #expect(
            try face(brushes[0], Self.top, tools).settings == [.removeParameter("nomarks"), .addParameter("metal")])
        #expect(FaceFacts(tools).flags[marks] == .same(false) && FaceFacts(tools).flags[metal] == .same(true))
        tools.setFlag(marks, isOn: true)
        tools.setFlag(metal, isOn: false)
        #expect(try face(brushes[0], Self.top, tools).settings.isEmpty)
    }

    @Test("Density, subdivision and light are set and taken away again")
    func settings() throws {
        let (tools, brushes) = try open(.fakk2)
        tools.session.faces = [MapFaceID(brush: brushes[0], index: Self.top)]
        tools.setSetting(.density, to: 64)
        tools.setSetting(.light, to: 75)
        tools.setSetting(.density, to: 128)
        #expect(try face(brushes[0], Self.top, tools).settings == [.density(128), .light(75)])
        let facts = FaceFacts(tools)
        #expect(facts.settings[.density] == .same(128) && facts.settings[.subdivision] == .same(nil))
        tools.setSetting(.density, to: nil)
        #expect(try face(brushes[0], Self.top, tools).settings == [.light(75)])
        let (quake2, others) = try open(.quake2)
        quake2.session.faces = [MapFaceID(brush: others[0], index: Self.top)]
        quake2.setSetting(.light, to: 200)
        #expect(try face(others[0], Self.top, quake2).flags?.value == 200)
    }
}
