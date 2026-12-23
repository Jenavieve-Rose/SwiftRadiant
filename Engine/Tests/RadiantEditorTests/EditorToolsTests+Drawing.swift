// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Observation
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantTestSupport
import Synchronization
import Testing

@testable import RadiantEditor

extension EditorToolsTests {
    @Test("A rectangle drawn in a flat view becomes a brush as deep as asked", arguments: games)
    func drawingFlat(game: GameID) throws {
        let (tools, _, _) = try open(game)
        tools.beginDraw(at: .flat(.top, [101, 98]), on: nil, depth: 0...32, grid: 16)
        tools.drag(to: .flat(.top, [40, 170]))
        tools.release()
        #expect(!tools.isDragging)
        #expect(boxes(tools.session).last == MapBox(minimum: [48, 96, 0], maximum: [96, 176, 32]))
        #expect(tools.session.undoName == "Draw Brush")
        #expect(tools.session.selection.count == 1)
    }

    @Test("In 3D a rectangle is drawn on the floor, then pulled to its height")
    func drawingSolid() throws {
        let (tools, _, _) = try open()
        tools.beginDraw(at: try above([128, 0, 0]), on: nil, depth: 0...64, grid: 16)
        tools.drag(to: try above([192, 64, 0]))
        tools.release()
        #expect(tools.isDragging)
        #expect(boxes(tools.session).last == MapBox(minimum: [128, 0, 0], maximum: [192, 64, 16]))
        tools.drag(to: try above([160, 32, 96]))
        tools.release()
        #expect(!tools.isDragging)
        #expect(boxes(tools.session).last?.maximum.z == 96)
        #expect(tools.session.undoName == "Draw Brush")
    }

    @Test("On a wall the rectangle lies on it, and the brush grows out of it")
    func drawingOnWalls() throws {
        let (tools, _, _) = try open()
        let ray = { (point: MapPoint) in try #require(PickRay(origin: point + [100, 0, 0], direction: [-1, 0, 0])) }
        tools.beginDraw(
            at: .solid(try ray([64, 16, 16])), on: (point: [64, 16, 16], normal: [1, 0, 0]), depth: 0...64, grid: 16)
        tools.drag(to: .solid(try ray([64, 48, 48])))
        #expect(boxes(tools.session).last == MapBox(minimum: [64, 16, 16], maximum: [80, 48, 48]))
        tools.cancel()
        #expect(boxes(tools.session).count == 1)
    }
}
