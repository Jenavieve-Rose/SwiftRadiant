// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantEntities
import RadiantFileSystem
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import RadiantTestSupport
import Testing

@testable import RadiantInterface

extension ViewportInputTests {
    @Test("An entity dropped on a wall stands against it, and one of brushes takes the brush under the pointer")
    func dropping() async throws {
        let window = try await Window()
        while window.scene.catalogs[.entities] == nil { try await Task.sleep(for: .milliseconds(2)) }
        #expect(window.scene.catalogs[.models] == nil, "The test's game has no model files")
        #expect(window.view.drop(.entity("light"), at: CGPoint(x: 400, y: 300)))
        let count = window.scene.session.document.entities.count
        while window.scene.session.document.entities.count == count { try await Task.sleep(for: .milliseconds(2)) }
        let light = try #require(window.scene.session.document.entities.last)
        // The first brush's near side is at 56, and the light's box touches it.
        let box = try #require(window.scene.looks?.look(of: light).box)
        #expect(light.className == "light" && box.maximum.x == 56 && window.scene.session.selection == [light.id])

        try await window.settle()
        #expect(window.view.drop(.entity("func_door"), at: CGPoint(x: 400, y: 300)))
        let door = try #require(window.scene.session.document.entities.last)
        #expect(door.className == "func_door" && door.primitives.count == 1)
        try await window.settle()
        // The brush of an entity isn't taken from it.
        #expect(window.view.drop(.entity("func_door"), at: CGPoint(x: 400, y: 300)))
        try await window.settle()
        #expect(!window.view.drop(.entity("func_door"), at: CGPoint(x: 400, y: 300)))
        #expect(!window.view.drop(.entity("nobody_knows"), at: CGPoint(x: 400, y: 300)))
        window.model.panels.choose(.entity("light"))
        window.model.panels.choose(.model("models/lamp.md3"))
        #expect(window.model.panels.chosen == [.entities: "light", .models: "models/lamp.md3"])
    }

    @Test("A sound dropped into the map becomes the game's own speaker with that sound")
    func droppingSound() async throws {
        let window = try await Window()
        while window.scene.catalogs[.entities] == nil { try await Task.sleep(for: .milliseconds(2)) }
        #expect(window.view.drop(.sound("world/wind.wav"), at: CGPoint(x: 400, y: 300)))
        let count = window.scene.session.document.entities.count
        while window.scene.session.document.entities.count == count { try await Task.sleep(for: .milliseconds(2)) }
        let speaker = try #require(window.scene.session.document.entities.last)
        #expect(speaker.className == "target_speaker" && speaker.value(forKey: "noise") == "sound/world/wind.wav")
        #expect(speaker.value(forKey: "origin") != nil && window.scene.session.selection == [speaker.id])
        window.model.panels.choose(.sound("world/wind.wav"))
        #expect(window.model.panels.chosen == [.sounds: "world/wind.wav"])
    }

    @Test("While a target is picked, a click connects to an entity, and Escape ends it")
    func connecting() async throws {
        let window = try await Window()
        while window.scene.catalogs[.entities] == nil { try await Task.sleep(for: .milliseconds(2)) }
        let tools = window.scene.tools
        let plate = try #require(window.scene.looks?.catalog["trigger_multiple"])
        let door = try #require(window.scene.looks?.catalog["func_door"])
        tools.session.selection = [window.brushes[1]]
        tools.makeEntity(plate)
        let trigger = try #require(tools.session.selection.first)
        tools.session.selection = [window.brushes[0]]
        tools.makeEntity(door)
        let target = try #require(tools.session.selection.first)
        try await window.settle()

        tools.session.selection = [trigger]
        tools.beginConnecting()
        try window.key(.keyDown, 53)
        #expect(!tools.isConnecting && tools.session.selection == [trigger])
        tools.beginConnecting()
        try window.click(400, 300)
        #expect(!tools.isConnecting && tools.session.selection == [trigger])
        let links = tools.session.document.links(of: [trigger])
        #expect(links.count == 1 && links.first?.from == trigger && links.first?.to == target)
    }

    @Test("H hides what is selected, so that a click finds what is behind it, and Shift-H shows it again")
    func hiding() async throws {
        let window = try await Window()
        try window.click(400, 300)
        try window.key(.keyDown, 4)
        #expect(window.scene.hidden == [window.brushes[0]] && window.scene.session.selection.isEmpty)
        #expect(try window.click(400, 300) == window.brushes[1])
        window.scene.session.selection = []
        try window.key(.keyDown, 4, .shift)
        try await window.settle()
        #expect(window.scene.hidden.isEmpty)
        #expect(try window.click(400, 300) == window.brushes[0])
    }

    @Test("Delete removes what is selected")
    func deleting() async throws {
        let window = try await Window()
        _ = try window.click(400, 300)
        try window.key(.keyDown, 51)
        #expect(window.brushes.count == 1 && window.scene.session.undoName == "Delete")
    }

    @Test("The arrows move what is selected as the view shows it, and Option raises it")
    func nudging() async throws {
        let window = try await Window()
        let state = window.model.state
        state.gridStep = 8
        // The viewer looks along x, so away is x and right is −y.
        #expect(state.step(.up) == [8, 0, 0] && state.step(.right) == [0, -8, 0] && state.step(.raise) == [0, 0, 8])
        state.camera.yaw = 100
        #expect(state.step(.up) == [0, 8, 0] && state.step(.left) == [-8, 0, 0])
        window.showTop()
        #expect(state.step(.up) == [0, 8, 0] && state.step(.left) == [-8, 0, 0])
        window.scene.session.selection = [window.brushes[0]]
        try window.key(.keyDown, 124)
        try window.key(.keyDown, 126, .option)
        try await window.settle()
        #expect(window.boxes[0] == MapBox(minimum: [64, -8, 0], maximum: [80, 8, 16]))
    }

    @Test("Copy, Paste, Cut and Delete go through the clipboard, and pasted objects come to the view's middle")
    func clipboard() async throws {
        let window = try await Window()
        // One of its own, as the user's clipboard is not for tests.
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SwiftRadiantTests"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        window.view.pasteboard = pasteboard
        window.showTop()
        window.model.state.gridStep = 8
        var problem: String?
        window.view.onPasteProblem = { problem = $0 }
        window.view.paste(nil)
        #expect(problem != nil && window.brushes.count == 2)
        window.scene.session.selection = [window.brushes[0]]
        window.view.copy(nil)
        window.view.paste(nil)
        try await window.settle()
        #expect(window.boxes.last == MapBox(minimum: [-8, -8, -8], maximum: [8, 8, 8]))
        window.view.paste(inPlace: true)
        try await window.settle()
        #expect(window.boxes.last == window.boxes[0])
        window.view.cut(nil)
        window.view.delete(nil)
        #expect(window.brushes.count == 3 && window.scene.session.undoName == "Cut")
    }

    @Test("The newest box is right before the drawing has followed a move")
    func newestBox() async throws {
        let window = try await Window()
        let session = window.scene.session
        try session.edit("Add") { document throws(MapEditError) in
            try document.addEntity(
                .init(pairs: [
                    .init(key: "classname", value: "light"), .init(key: "origin", value: "0 0 0"),
                ]))
        }
        try await window.settle()
        for id in [window.brushes[0], session.document.entities[1].id] {
            session.selection = [id]
            window.scene.refreshSelection()
            let old = window.scene.selectionBox
            window.scene.tools.nudge(by: [1, 0, 0])
            #expect(window.scene.selectionBox == old && !old.isEmpty)
            #expect(
                window.scene.newestBox() == MapBox(minimum: old.minimum + [1, 0, 0], maximum: old.maximum + [1, 0, 0]))
            try await window.settle()
        }
    }
}
