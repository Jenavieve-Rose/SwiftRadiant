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
    /// Opens the window with the first brush selected in the top view, four points for each unit.
    ///
    /// - Parameter key: The key of the tool to choose.
    /// - Returns: The window. The brush is 64 points wide, around 400, 300.
    /// - Throws: An error when this Mac can't do it.
    private func openClose(with key: UInt16) async throws -> Window {
        let window = try await Window()
        window.showTop()
        window.model.state.gridStep = 8
        window.model.state[.top] = FlatCamera(center: [64, 0], scale: 4)
        _ = try window.click(400, 300)
        try window.key(.keyDown, key)
        try await window.settle()
        return window
    }

    @Test("R shows a ring, which turns the brush")
    func rotating() async throws {
        let window = try await openClose(with: 15)
        let ring = try #require(window.model.labels.rings.first)
        #expect(window.model.labels.rings.count == 1 && ring.axis == .z)
        let radius = try #require(ring.points.map { hypot($0.x - 400, $0.y - 300) }.max())
        #expect(radius > 45)
        try window.mouse(.leftMouseDown, 400 + radius, 300)
        let (across, down) = (cos(Double.pi / 4) * radius, -sin(Double.pi / 4) * radius)
        try window.mouse(.leftMouseDragged, 400 + across, 300 + down)
        window.view.followPointer()
        #expect(window.scene.tools.turnedDegrees == 45)
        try window.mouse(.leftMouseUp, 400 + across, 300 + down)
        try await window.settle()
        #expect(window.scene.session.undoName == "Rotate")
        #expect(abs(window.boxes[0].size.x - 16 * 2.0.squareRoot()) < 0.01)
    }

    @Test("T shows corners too, and G slides a side")
    func scalingAndShearing() async throws {
        let window = try await openClose(with: 17)
        #expect(window.model.labels.handles.count == 8)
        try window.mouse(.leftMouseDown, 432, 268)
        try window.mouse(.leftMouseDragged, 464, 236)
        try window.mouse(.leftMouseUp, 464, 236)
        try await window.settle()
        #expect(window.boxes[0] == MapBox(minimum: [56, -8, -8], maximum: [80, 16, 8]))
        #expect(window.scene.session.undoName == "Scale")
        window.scene.session.undo()
        try window.key(.keyDown, 5)
        try await window.settle()
        #expect(window.model.labels.handles.count == 4)
        try window.mouse(.leftMouseDown, 400, 268)
        try window.mouse(.leftMouseDragged, 432, 268)
        try window.mouse(.leftMouseUp, 432, 268)
        try await window.settle()
        #expect(window.scene.session.undoName == "Shear")
        #expect(abs(window.boxes[0].size.x - 24) < 0.01)
    }

    @Test("C cuts along a line that is dragged; Space keeps the other side, and Return cuts")
    func clipping() async throws {
        let window = try await openClose(with: 8)
        try window.mouse(.leftMouseDown, 400, 250)
        try window.mouse(.leftMouseDragged, 400, 300)
        try window.mouse(.leftMouseDragged, 400, 350)
        try window.mouse(.leftMouseUp, 400, 350)
        #expect(window.scene.tools.canClip && window.brushes.count == 3)
        try await window.settle()
        #expect(window.model.labels.clipPoints.count == 2)
        let first = window.boxes[0]
        try window.key(.keyDown, 49)
        try await window.settle()
        #expect(window.boxes[0] != first)
        // A point can be moved until the cut is made. The grid took it to 16 units below the middle.
        try window.mouse(.leftMouseDown, 400, 364)
        try window.mouse(.leftMouseDragged, 432, 364)
        try window.mouse(.leftMouseUp, 432, 364)
        #expect(window.scene.tools.clipPoints.count == 2 && window.scene.tools.clipPoints[1].x == 72)
        try window.key(.keyDown, 36)
        #expect(window.brushes.count == 2 && window.scene.session.undoName == "Clip")
        #expect(window.scene.tools.tool == .clip && window.scene.tools.clipPoints.isEmpty)
    }

    @Test("Escape takes a cut's points back before it leaves the tool")
    func leavingClip() async throws {
        let window = try await openClose(with: 8)
        try window.click(400, 250)
        #expect(window.scene.tools.clipPoints.count == 1)
        try window.key(.keyDown, 53)
        #expect(window.scene.tools.clipPoints.isEmpty && window.scene.tools.tool == .clip)
        try window.key(.keyDown, 53)
        #expect(window.scene.tools.tool == .select && !window.scene.session.selection.isEmpty)
    }

    @Test("Undo and Redo during a drag or a cut only end that, and the change before it stays")
    func undoingAnAction() async throws {
        let window = try await openClose(with: 8)
        let tools = window.scene.tools
        tools.nudge(by: [8, 0, 0])
        #expect(tools.session.undoName == "Move" && !tools.isActing)
        try window.click(400, 250)
        #expect(tools.clipPoints.count == 1 && tools.isActing)
        window.model.undo()
        #expect(tools.clipPoints.isEmpty && !tools.isActing && tools.session.undoName == "Move")

        // What the pointer still does until it is let go changes nothing.
        tools.tool = .draw
        try window.mouse(.leftMouseDown, 200, 200)
        try window.mouse(.leftMouseDragged, 264, 264)
        #expect(tools.isActing)
        window.model.redo()
        #expect(window.brushes.count == 2 && !tools.isActing)
        try window.mouse(.leftMouseDragged, 280, 280)
        try window.mouse(.leftMouseUp, 280, 280)
        #expect(window.brushes.count == 2 && tools.session.undoName == "Move" && tools.session.redoName == nil)

        window.model.undo()
        #expect(tools.session.undoName == "Add" && tools.session.redoName == "Move")
        window.model.redo()
        #expect(tools.session.undoName == "Move")
    }

    @Test("Flips go across and up the view that was used last")
    func flipping() async throws {
        let window = try await openClose(with: 53)
        #expect(window.model.state.flipAxis(isVertical: false) == .x)
        #expect(window.model.state.flipAxis(isVertical: true) == .y)
        window.model.state.kinds[0] = .side
        #expect(window.model.state.flipAxis(isVertical: false) == .y)
        #expect(window.model.state.flipAxis(isVertical: true) == .z)
        // The viewer looks east, so across is north and south.
        window.model.state.kinds[0] = .perspective
        #expect(window.model.state.flipAxis(isVertical: false) == .y)
        #expect(window.model.state.flipAxis(isVertical: true) == .z)
    }

    @Test("B draws in a flat view, Escape first takes the drawing back, then the tool, then the selection")
    func drawing() async throws {
        let window = try await Window()
        window.showTop()
        try window.key(.keyDown, 11)
        #expect(window.scene.tools.tool == .draw)
        try window.mouse(.leftMouseDown, 200, 200)
        try window.mouse(.leftMouseDragged, 264, 264)
        try window.key(.keyDown, 53)
        #expect(window.brushes.count == 2 && window.scene.tools.tool == .draw)
        try window.mouse(.leftMouseUp, 264, 264)
        try window.mouse(.leftMouseDown, 200, 200)
        try window.mouse(.leftMouseDragged, 264, 264)
        try window.mouse(.leftMouseUp, 264, 264)
        #expect(window.brushes.count == 3 && window.scene.session.undoName == "Draw Brush")
        #expect(window.scene.session.selection == [window.brushes[2]])
        try window.key(.keyDown, 53)
        #expect(window.scene.tools.tool == .select && !window.scene.session.selection.isEmpty)
        try window.key(.keyDown, 53)
        #expect(window.scene.session.selection.isEmpty)
    }

    @Test("In 3D a brush drawn on a wall grows with the pointer until the next click")
    func drawingSolid() async throws {
        let window = try await Window()
        window.model.state.gridStep = 4
        window.scene.tools.tool = .draw
        // The first brush's west side fills the middle of the view.
        try window.mouse(.leftMouseDown, 390, 290)
        try window.mouse(.leftMouseDragged, 415, 312)
        try window.mouse(.leftMouseUp, 415, 312)
        #expect(window.brushes.count == 3 && window.scene.tools.isDragging)
        try window.mouse(.mouseMoved, 380, 300)
        try window.mouse(.leftMouseDown, 380, 300)
        try window.mouse(.leftMouseUp, 380, 300)
        #expect(!window.scene.tools.isDragging && window.scene.session.undoName == "Draw Brush")
        try await window.settle()
        #expect(window.boxes[2].maximum.x == 56)
    }

    @Test("In a new map a drag in the 3D view draws a brush on the floor, which has a grid")
    func newMap() async throws {
        let window = try await Window()
        let scene = window.scene
        scene.session.selectAll()
        #expect(scene.tools.deleteSelection())
        try await window.settle()
        window.model.place(in: MapDocument(dialect: scene.session.profile.map))
        #expect(scene.floorGridStep(window.model.state) == 16, "An empty map shows where the floor is")
        scene.tools.tool = .draw
        try window.mouse(.leftMouseDown, 300, 420)
        try window.mouse(.leftMouseDragged, 420, 480)
        try window.mouse(.leftMouseUp, 420, 480)
        #expect(scene.tools.isPullingHeight)
        // The rectangle is pulled to its height, and a click ends it.
        try window.mouse(.mouseMoved, 420, 380)
        window.view.followPointer()
        try window.mouse(.leftMouseDown, 420, 380)
        try window.mouse(.leftMouseUp, 420, 380)
        try await window.settle()
        #expect(!scene.tools.isPullingHeight && !scene.isEmpty)
        let box = try #require(window.boxes.first)
        #expect(window.boxes.count == 1)
        #expect(box.minimum.z == 0 && (0..<3).allSatisfy { box.size[$0] >= 16 })
        #expect(scene.floorGridStep(window.model.state) == 16, "It stays while something is drawn")
        scene.tools.tool = .select
        #expect(scene.floorGridStep(window.model.state) == nil)
        scene.tools.tool = .draw
        window.model.state.showsGrid = false
        #expect(scene.floorGridStep(window.model.state) == nil)
    }
}
