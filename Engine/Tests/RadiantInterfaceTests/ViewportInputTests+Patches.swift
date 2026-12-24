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
    /// Opens the window with a cylinder along x in place of the first brush, seen from the top at four points a unit.
    ///
    /// - Returns: The window. The cylinder is 64 points wide and high, around 400, 300.
    /// - Throws: An error when this Mac can't do it.
    private func openCylinder() async throws -> Window {
        let window = try await Window()
        window.showTop()
        window.model.state.gridStep = 8
        window.model.state[.top] = FlatCamera(center: [64, 0], scale: 4)
        window.scene.session.selection = [window.brushes[0]]
        window.scene.tools.makePatches(.cylinder, along: .x)
        try await window.settle()
        return window
    }

    /// The only curve that is selected.
    ///
    /// - Parameter window: The window.
    /// - Returns: The curve.
    /// - Throws: An error when there is none, or more than one.
    private func curve(in window: Window) throws -> MapPatch {
        let session = window.scene.session
        let patches = session.document.world?.primitives.compactMap { primitive -> MapPatch? in
            guard session.selection.contains(primitive.id), case .patch(let patch) = primitive else { return nil }
            return patch.shape
        }
        #expect(patches?.count == 1)
        return try #require(patches?.first)
    }

    @Test("The Bend tool shows a ring only where a curve can bend, and a drag on it bends")
    func bending() async throws {
        let window = try await openCylinder()
        let tools = window.scene.tools
        let straight = try curve(in: window)
        tools.tool = .bend
        try await window.settle()
        let ring = try #require(window.model.labels.rings.first)
        #expect(window.model.labels.rings.count == 1 && ring.axis == .z)
        let radius = try #require(ring.points.map { hypot($0.x - 400, $0.y - 300) }.max())
        try window.mouse(.leftMouseDown, 400 + radius, 300)
        try window.mouse(.leftMouseDragged, 400, 300 - radius)
        window.view.followPointer()
        #expect(tools.turnedDegrees == 90)
        try window.mouse(.leftMouseUp, 400, 300 - radius)
        try await window.settle()
        #expect(window.scene.session.undoName == "Bend")
        #expect(try curve(in: window) != straight)

        // Seen from the front, a cylinder that lies along x bends around y; from its end it can't bend.
        window.scene.session.undo()
        window.model.state.kinds[0] = .side
        try await window.settle()
        #expect(window.model.labels.rings.isEmpty)
    }

    @Test("V shows a curve's control points and the net between them, and a drag moves a point")
    func movingControlPoints() async throws {
        let window = try await openCylinder()
        let (tools, labels) = (window.scene.tools, window.model.labels)
        try window.key(.keyDown, 9)
        try await window.settle()
        #expect(tools.tool == .vertices && !labels.nets.isEmpty)
        let before = try curve(in: window)
        let corner = try #require(
            labels.corners.first { abs($0.place.x - 432) < 0.01 && abs($0.place.y - 268) < 0.01 })
        try window.mouse(.leftMouseDown, corner.place.x, corner.place.y)
        #expect(!tools.chosenHandles.isEmpty)
        try window.mouse(.leftMouseDragged, 464, 236)
        window.view.followPointer()
        try window.mouse(.leftMouseUp, 464, 236)
        try await window.settle()
        #expect(window.scene.session.undoName == "Move Vertices")
        let after = try curve(in: window)
        let moved = zip(before.columns.joined(), after.columns.joined()).map { $1.position - $0.position }
        #expect(moved.contains { simd_distance($0, [8, 8, 0]) < 1e-9 })
        #expect(moved.contains { simd_length($0) < 1e-9 })
    }
}
