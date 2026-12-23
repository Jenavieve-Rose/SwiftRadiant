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

/// What the mouse and the keys do in a real window, by the events that AppKit would send.
@Suite("Viewport input", .tags(.gpu))
@MainActor
struct ViewportInputTests {
    @Test("A click finds the nearest brush, a second one what is behind it, and one beside them nothing")
    func clicking() async throws {
        let window = try await Window()
        let brushes = window.brushes
        #expect(try window.click(400, 300) == brushes[0])
        #expect(try window.click(400, 300) == brushes[1])
        #expect(try window.click(400, 300) == brushes[0])
        #expect(try window.click(20, 20) == nil)
    }

    @Test("A drag moves the brush under the pointer in one step, and with Option a copy")
    func moving() async throws {
        let window = try await Window()
        window.showTop()
        // The first brush is 64 units to the right of the middle.
        try window.mouse(.leftMouseDown, 464, 300)
        try window.mouse(.leftMouseDragged, 465, 300)
        #expect(!window.scene.tools.isDragging)
        try window.mouse(.leftMouseDragged, 464, 250)
        try window.mouse(.leftMouseUp, 464, 250)
        try await window.settle()
        #expect(window.boxes[0] == MapBox(minimum: [56, 40, -8], maximum: [72, 56, 8]))
        #expect(window.scene.session.undoName == "Move")
        try window.mouse(.leftMouseDown, 464, 252)
        try window.mouse(.leftMouseDragged, 464, 380, .option)
        try window.mouse(.leftMouseUp, 464, 380)
        #expect(window.brushes.count == 3 && window.scene.session.undoName == "Duplicate")
    }

    @Test("Pressing what is selected and letting go without a drag still goes on to what is behind it")
    func clickingSelected() async throws {
        let window = try await Window()
        _ = try window.click(400, 300)
        try window.mouse(.leftMouseDown, 400, 300)
        #expect(window.scene.session.selection == [window.brushes[0]])
        try window.mouse(.leftMouseUp, 400, 300)
        #expect(window.scene.session.selection == [window.brushes[1]])
    }

    @Test("A handle on a side resizes the brush")
    func resizing() async throws {
        let window = try await Window()
        window.showTop()
        window.model.state.gridStep = 8
        window.model.state[.top].scale = 4
        window.model.state[.top].center = [64, 0]
        _ = try window.click(400, 300)
        try await window.settle()
        // The box is 64 points wide on the screen.
        let handle = try #require(window.model.labels.handle(at: CGPoint(x: 432, y: 300)))
        #expect(handle.axis == .x && handle.isHigh)
        try window.mouse(.leftMouseDown, 432, 300)
        try window.mouse(.leftMouseDragged, 500, 310)
        try window.mouse(.leftMouseUp, 500, 310)
        try await window.settle()
        #expect(window.boxes[0] == MapBox(minimum: [56, -8, -8], maximum: [88, 8, 8]))
        #expect(window.scene.session.undoName == "Resize")
    }

    @Test("F selects faces, Shift adds one, Option copies a texture, and a drag moves the wall")
    func faces() async throws {
        let window = try await Window()
        let (session, brushes) = (window.scene.session, window.brushes)
        try window.key(.keyDown, 3)
        #expect(window.scene.tools.tool == .faces)
        // The viewer looks along x at the west side of the first brush.
        try window.click(400, 300)
        let west = MapFaceID(brush: brushes[0], index: 3)
        #expect(session.faces == [west] && session.selection.isEmpty)
        window.scene.tools.applyTexture("new")
        window.showTop()
        try await window.settle()
        // The east side of the second brush is a line at x 136.
        try window.mouse(.leftMouseDown, 536, 300, .option)
        try window.mouse(.leftMouseUp, 536, 300)
        #expect(session.undoName == "Copy Texture" && session.faces == [west])
        try window.mouse(.leftMouseDown, 536, 300, .shift)
        #expect(session.faces.count == 2)
        try window.mouse(.leftMouseDown, 536, 300)
        try window.mouse(.leftMouseDragged, 565, 310)
        try window.mouse(.leftMouseUp, 565, 310)
        try await window.settle()
        #expect(session.undoName == "Move Face")
        #expect(window.boxes[1] == MapBox(minimum: [120, -8, -8], maximum: [160, 8, 8]))
        try window.click(20, 20)
        #expect(session.faces.isEmpty)
    }

    @Test("With four views a click goes to the one under the pointer")
    func fourViews() async throws {
        let window = try await Window()
        window.model.state.arrangement = .four
        window.model.state[.top].center = [128, 0]
        // The top view fills the upper right quarter, and its middle is on the second brush.
        #expect(try window.click(600 + 8, 150) == window.brushes[1])
        #expect(window.model.state.active == 1)
    }

    @Test("A held key flies, and leaving the view lets go of it")
    func flying() async throws {
        let window = try await Window()
        try window.key(.keyDown, 13)
        #expect(window.view.motion.directions == [.forward])
        try window.key(.keyDown, 2)
        try window.key(.keyUp, 13)
        #expect(window.view.motion.directions == [.right])
        _ = window.view.resignFirstResponder()
        #expect(!window.view.motion.isMoving)
    }

    @Test("A drag goes on from the pointer's newest place once the views show its last step")
    func pacing() async throws {
        let window = try await Window()
        let (scene, view) = (window.scene, window.view)
        // While textures load, a drag doesn't wait.
        while scene.progress != nil || !scene.isReadyForStep { try await Task.sleep(for: .milliseconds(2)) }
        scene.session.selection = [window.brushes[0]]
        scene.tools.beginMove(at: .flat(.top, .zero), grabbed: .zero, grid: 16)
        var steps: [Double] = []
        /// Moves the pointer, and lets a frame come.
        func frame(_ x: Double) {
            view.waitingStep = {
                steps.append(x)
                scene.tools.drag(to: .flat(.top, [x, 0]))
            }
            view.followPointerWhenReady()
        }
        for x in [16.0, 32, 48] { frame(x) }
        #expect(steps == [16])
        #expect(view.waitingStep != nil)
        while !scene.isReadyForStep { try await Task.sleep(for: .milliseconds(2)) }
        view.followPointerWhenReady()
        #expect(steps == [16, 48])
        // Letting go doesn't wait, so the drag ends where the pointer is.
        frame(64)
        view.followPointer()
        #expect(steps == [16, 48, 64])
        scene.tools.cancel()
    }
}
