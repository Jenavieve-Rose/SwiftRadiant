// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Foundation
import Testing

@testable import RadiantInterface

/// Where the panels are, and what is remembered of it.
@Suite("Places of the panels")
@MainActor
struct PanelPlaceTests {
    /// A window's room for panels.
    private let area = CGSize(width: 1400, height: 800)

    /// The heights the panels would like.
    private let heights: [PanelKind: CGFloat] = [.map: 300, .uv: 400, .compile: 200, .inspector: 900, .browser: 236]

    /// Returns where the panels are.
    private func frames(
        _ open: [PanelKind], in area: CGSize? = nil, places: [PanelKind: PanelPlace] = [:], drag: PanelDrag? = nil
    ) -> [PanelKind: CGRect] {
        PanelArrangement(area: area ?? self.area, places: places, drag: drag).frames(of: open) { kind, room in
            CGSize(width: min(kind.width, room.width), height: min(heights[kind] ?? 0, room.height))
        }
    }

    @Test(
        "At first the Map is on the left, Compile and the Inspector are on the right, and the browser is in the corner")
    func defaults() {
        let frames = self.frames(PanelKind.allCases)
        #expect(frames[.map] == CGRect(x: 0, y: 0, width: 268, height: 300))
        #expect(frames[.compile] == CGRect(x: 1080, y: 0, width: 320, height: 200))
        #expect(frames[.inspector] == CGRect(x: 1104, y: 210, width: 296, height: 344), "It ends above the browser")
        #expect(frames[.browser] == CGRect(x: 740, y: 564, width: 660, height: 236))
        #expect(frames[.uv] == CGRect(x: 774, y: 0, width: 296, height: 400))
    }

    @Test("In a low window the browser is beside the panels on the right, below the Map")
    func lowWindow() {
        let area = CGSize(width: 940, height: 482)
        let frames = self.frames([.map, .compile, .inspector, .browser], in: area)
        #expect(frames[.browser] == CGRect(x: 0, y: 246, width: 610, height: 236))
        #expect(frames[.map]?.height == 236 && frames[.inspector]?.height == 272)
        #expect(self.frames([.browser], in: area)[.browser]?.maxX == 940, "Alone it has the corner")
    }

    @Test("A panel that was moved leaves its room to the others")
    func movedPanel() {
        let place = PanelPlace(of: CGRect(x: 300, y: 100, width: 320, height: 200), in: area)
        let frames = self.frames([.compile, .inspector], places: [.compile: place])
        #expect(frames[.compile] == CGRect(x: 300, y: 100, width: 320, height: 200))
        #expect(frames[.inspector] == CGRect(x: 1104, y: 0, width: 296, height: 800))
    }

    @Test("A place counts from the nearest sides, and a panel never leaves the window")
    func nearestSides() {
        let place = PanelPlace(of: CGRect(x: 1000, y: 580, width: 320, height: 200), in: area)
        let large = CGSize(width: 1600, height: 1000)
        #expect(frames([.compile], in: large, places: [.compile: place])[.compile]?.origin == CGPoint(x: 1200, y: 780))
        let small = CGSize(width: 350, height: 210)
        #expect(frames([.compile], in: small, places: [.compile: place])[.compile]?.origin == .zero)
        let high = PanelPlace(of: CGRect(x: 0, y: 700, width: 296, height: 40), in: area)
        let inspector = frames([.inspector], places: [.inspector: high])[.inspector]
        #expect(
            inspector.map { CGRect(origin: .zero, size: area).contains($0) } == true, "\(String(describing: inspector))"
        )
    }

    @Test("A panel follows the pointer within the window, and only one that was moved gets a place")
    func dragging() {
        let panels = PanelState()
        panels.area = area
        let start = CGRect(x: 1080, y: 0, width: 320, height: 200)
        panels.drag(.compile, from: start, by: CGSize(width: -500, height: 90))
        #expect(frames([.compile], drag: panels.drag)[.compile] == CGRect(x: 580, y: 90, width: 320, height: 200))
        #expect(!panels.places.hasMoved, "It isn't there yet")
        panels.drag(.compile, from: start, by: CGSize(width: 900, height: -90))
        #expect(panels.drag?.frame.origin == CGPoint(x: 1080, y: 0))
        panels.drag(.compile, from: start, by: CGSize(width: -500, height: 90))
        panels.drop(.compile)
        #expect(panels.drag == nil && panels.order.last == .compile)
        #expect(Array(panels.places.all.keys) == [.compile])
        panels.raise(.map)
        #expect(panels.order.suffix(2) == [.compile, .map] && panels.order.count == PanelKind.allCases.count)
        #expect(frames([.compile], places: panels.places.all)[.compile]?.origin == CGPoint(x: 580, y: 90))
    }

    @Test("A panel that is closed while it is dragged stays there, and the drag of another goes on")
    func closingWhileDragging() {
        let panels = PanelState()
        panels.area = area
        let start = CGRect(x: 1080, y: 0, width: 320, height: 200)
        panels.drag(.compile, from: start, by: CGSize(width: -500, height: 90))
        panels.drop(.map)
        #expect(panels.drag?.kind == .compile && !panels.places.hasMoved)
        panels.drop(.compile)
        #expect(panels.drag == nil && Array(panels.places.all.keys) == [.compile])
    }

    @Test("The app remembers the places, and forgets them when the panels go back")
    func remembered() throws {
        let name = "Panels-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let place = PanelPlace(of: CGRect(x: 40, y: 50, width: 268, height: 300), in: area)
        PanelPlaces(defaults: defaults).all[.map] = place
        let again = PanelPlaces(defaults: defaults)
        #expect(again.all == [.map: place] && again.hasMoved)
        again.reset()
        #expect(!again.hasMoved && !PanelPlaces(defaults: defaults).hasMoved)
        defaults.set(Data("damaged".utf8), forKey: PanelPlaces.key)
        #expect(!PanelPlaces(defaults: defaults).hasMoved)
    }

    @Test("Every window has the same places")
    func shared() throws {
        let name = "Panels-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let library = GameLibrary(defaults: defaults)
        #expect(MapWindowModel(library: library).panels.places === MapWindowModel(library: library).panels.places)
    }
}
