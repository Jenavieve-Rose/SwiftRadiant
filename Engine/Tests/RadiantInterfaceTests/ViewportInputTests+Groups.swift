// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantInterface

extension ViewportInputTests {
    @Test("A click selects a whole group, a double-click goes inside, and Escape comes out a step at a time")
    func groups() async throws {
        let window = try await Window()
        let (session, tools, brushes) = (window.scene.session, window.scene.tools, window.brushes)
        window.showTop()
        session.selection = Set(brushes)
        tools.groupSelection()
        try await window.settle()
        let group = try #require(session.document.groups.first).id
        session.selection = []
        try await window.settle()

        try window.click(468, 304)
        #expect(session.selection == Set(brushes) && session.openGroup == nil)
        // The first click of the two is on what is selected, and the second goes inside.
        try window.click(468, 304)
        try window.mouse(.leftMouseDown, 468, 304, clicks: 2)
        #expect(session.openGroup == group && session.selection == [brushes[0]])
        try window.mouse(.leftMouseDragged, 468, 254, clicks: 2)
        try window.mouse(.leftMouseUp, 468, 254, clicks: 2)
        try await window.settle()
        let lows = brushes.map { window.scene.shapes[$0]?.box.minimum.y ?? .nan }
        #expect(session.undoName == "Move" && lows[0] > 0 && lows[1] == -8)
        #expect(session.document.groups.count == 1)

        try window.key(.keyDown, 53)
        #expect(session.openGroup == nil && session.selection == Set(brushes))
        try window.key(.keyDown, 53)
        #expect(session.selection.isEmpty)
    }

    @Test("Clicking a group again goes on to what is behind it, and not to another brush of it")
    func groupsBehindEachOther() async throws {
        let window = try await Window()
        let (session, tools, brushes) = (window.scene.session, window.scene.tools, window.brushes)
        session.selection = [brushes[1]]
        tools.duplicate(by: [64, 0, 0])
        let last = session.selection
        session.selection = Set(brushes)
        tools.groupSelection()
        session.selection = []
        try await window.settle()
        try window.click(400, 300)
        #expect(session.selection == Set(brushes))
        try window.click(400, 300)
        #expect(session.selection == last)
        try window.click(400, 300)
        #expect(session.selection == Set(brushes))
    }
}
