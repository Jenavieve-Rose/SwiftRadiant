// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import Testing
import simd

@testable import RadiantInterface

extension ViewportInputTests {
    /// Opens the window with the first brush selected in the top view, four points for each unit.
    ///
    /// - Parameter key: The key of the tool to choose.
    /// - Returns: The window. The brush is 64 points wide, around 400, 300, and 16 units.
    /// - Throws: An error when this Mac can't do it.
    private func openCorners(with key: UInt16) async throws -> Window {
        let window = try await Window()
        window.showTop()
        window.model.state.gridStep = 8
        window.model.state[.top] = FlatCamera(center: [64, 0], scale: 4)
        _ = try window.click(400, 300)
        try window.key(.keyDown, key)
        try await window.settle()
        return window
    }

    @Test("V shows a dot on each corner, and a drag in a flat view takes the corners behind each other")
    func movingCorners() async throws {
        let window = try await openCorners(with: 9)
        let (tools, labels) = (window.scene.tools, window.model.labels)
        #expect(tools.tool == .vertices)
        #expect(labels.corners.count == 8 && labels.handles.isEmpty)
        try window.mouse(.leftMouseDown, 432, 268)
        #expect(tools.chosenHandles.count == 2)
        try window.mouse(.leftMouseDragged, 464, 236)
        window.view.followPointer()
        try window.mouse(.leftMouseUp, 464, 236)
        try await window.settle()
        #expect(window.scene.session.undoName == "Move Vertices")
        #expect(simd_distance(window.boxes[0].maximum, [80, 16, 8]) < 1e-9 && window.boxes[0].minimum == [56, -8, -8])
        #expect(tools.chosenHandles.count == 2)
        #expect(labels.corners.filter(\.isChosen).allSatisfy { hypot($0.place.x - 464, $0.place.y - 236) < 0.01 })
        // Beside the corners a click lets go of them, and the brush stays selected.
        _ = try window.click(100, 100)
        #expect(tools.chosenHandles.isEmpty && !window.scene.session.selection.isEmpty)
        _ = try window.click(100, 100)
        #expect(window.scene.session.selection.isEmpty)
    }

    @Test("X shows the edges, Shift chooses several, and Escape goes back a step at a time")
    func movingEdges() async throws {
        let window = try await openCorners(with: 7)
        let tools = window.scene.tools
        #expect(tools.tool == .edges)
        // Four upright edges are dots at the corners, and the others are in the middle of the sides.
        #expect(window.model.labels.corners.count == 12)
        _ = try window.click(432, 268)
        #expect(tools.chosenHandles.count == 1)
        try window.mouse(.leftMouseDown, 432, 332, .shift)
        try window.mouse(.leftMouseUp, 432, 332, .shift)
        #expect(tools.chosenHandles.count == 2)
        try window.mouse(.leftMouseDown, 432, 332)
        try window.mouse(.leftMouseDragged, 464, 332)
        try window.mouse(.leftMouseUp, 464, 332)
        try await window.settle()
        #expect(window.scene.session.undoName == "Move Edges")
        #expect(window.boxes[0] == MapBox(minimum: [56, -8, -8], maximum: [80, 8, 8]))
        try window.key(.keyDown, 53)
        #expect(tools.chosenHandles.isEmpty && tools.tool == .edges)
        try window.key(.keyDown, 53)
        #expect(tools.tool == .select && !window.scene.session.selection.isEmpty)
    }
}
