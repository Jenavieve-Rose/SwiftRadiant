// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Foundation
import RadiantEditor
import RadiantGames
import RadiantGeometry
import RadiantImages
import RadiantMap
import RadiantRenderer
import RadiantTestSupport
import Testing

@testable import RadiantInterface

/// What a window remembers: recent maps, open panels and the numbers over the views.
@Suite("A map window's state")
@MainActor
struct WindowModelTests {
    @Test("Recent maps keep their order, their number and their pictures")
    func recentMaps() async throws {
        let workspace = try TemporaryWorkspace()
        let name = "RecentMaps-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let recents = RecentMaps(defaults: defaults, folder: workspace.root)
        let red = RGBAImage(
            width: 8, height: 8, hasAlpha: false, pixels: Array(repeating: [250, 0, 0, 255], count: 64).flatMap(\.self))
        for index in 0..<14 { recents.add(URL(filePath: "/maps/\(index).map"), game: .quake) }
        recents.add(URL(filePath: "/maps/5.map"), game: .quake2)
        #expect(recents.entries.map(\.name).prefix(3) == ["5", "13", "12"])
        #expect(recents.entries.count == 12)
        recents.add(URL(filePath: "/more/13.map"), game: .quake)
        #expect(recents.entries.prefix(3).map(recents.title(of:)) == ["13 — more", "5", "13 — maps"])
        await recents.setPicture(try #require(CGImage.make(from: red)), for: URL(filePath: "/maps/5.map"))
        let again = RecentMaps(defaults: defaults, folder: workspace.root)
        #expect(again.entries == recents.entries)
        #expect(await again.picture(of: again.entries[1])?.width == 8)
        #expect(await again.picture(of: again.entries[0]) == nil)
        again.clear()
        #expect(again.entries.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: workspace.root.path()).isEmpty)
    }

    @Test("Tab hides the open panels and brings the same ones back")
    func panels() {
        let panels = PanelState()
        panels.showsInspector = true
        panels.toggleAll()
        #expect(!panels.hasPanels)
        panels.toggleAll()
        #expect(panels.showsInspector && !panels.showsMap)
    }

    @Test("The selection's sizes stand beside its edges in every view, and not outside of one")
    func labels() throws {
        let (labels, state) = (ViewLabels(), ViewState())
        let box = MapBox(minimum: [0, 0, 0], maximum: [64, 32, 16])
        let size = CGSize(width: 802, height: 602)
        state.kinds[0] = .top
        labels.update(box: box, state: state, size: size)
        #expect(labels.labels.map(\.length) == [64, 32])
        // One point is one unit, and the origin is in the middle.
        #expect(labels.labels[0].place == CGPoint(x: 401 + 32, y: 301 + 16))
        #expect(labels.labels[1].place == CGPoint(x: 401 + 64 + 22, y: 301 - 16))
        state[.top].center = [5000, 0]
        labels.update(box: box, state: state, size: size)
        #expect(labels.labels.isEmpty)
        state.kinds[0] = .perspective
        // Seen from straight ahead, no edge that shows the depth has room beside it.
        state.look(at: box, in: size)
        labels.update(box: box, state: state, size: size)
        #expect(Set(labels.labels.map(\.length)) == [32, 16])
        state.camera.yaw = 40
        state.camera.pitch = -25
        state.look(at: box, in: size)
        labels.update(box: box, state: state, size: size)
        #expect(Set(labels.labels.map(\.length)) == [64, 32, 16])
        labels.update(box: .empty, state: state, size: size)
        #expect(labels.labels.isEmpty)
    }

    @Test("Layers of the selection are hidden and shown again in one step each")
    func layers() throws {
        let session = EditorSession(profile: .profile(for: .quake3))
        var layer: MapDocument.ObjectID?
        try session.edit("Add") { document throws(MapEditError) in
            let gate = try document.addLayer(named: "Gate")
            layer = gate
            let light = MapDocument.Entity(pairs: [
                .init(key: "classname", value: "light"), .init(key: "origin", value: "0 0 0"),
            ])
            try document.move([try document.addEntity(light)], toLayer: gate)
        }
        let light = try #require(session.document.entities.first { $0.className == "light" })
        session.selection = [light.id]
        #expect(session.document.layer(of: light.id) == layer)
        session.closeLayers(hides: true)
        #expect(session.document.layers.map(\.isHidden) == [false, true])
        #expect(session.selection.isEmpty && session.undoName == "Hide Layer")
        session.openLayers()
        #expect(session.document.layers.allSatisfy { !$0.isHidden })
        session.undo()
        session.undo()
        #expect(session.undoName == "Add")
        session.selectAll()
        #expect(session.selection == [light.id])
    }

    @Test("The arrow keys go through the Map panel's rows, select them, and open and close them")
    func rowKeys() throws {
        let session = EditorSession(profile: .profile(for: .quake3))
        try session.edit("Add") { document throws(MapEditError) in
            for name in ["light", "path_corner"] {
                try document.addEntity(.init(pairs: [.init(key: "classname", value: name)]))
            }
        }
        let panels = PanelState()
        let layer = try #require(panels.rows(of: session).first)
        #expect(panels.rows(of: session).count == 1)
        panels.move(by: 1, in: session, adds: false)
        #expect(panels.currentRow == layer.id && session.selection.count == 2)
        panels.setOpen(true, in: session)
        let rows = panels.rows(of: session)
        #expect(rows.map(\.title).dropFirst() == ["light", "path_corner"])
        panels.move(by: 1, in: session, adds: false)
        #expect(panels.currentRow == rows[1].id && session.selection == [rows[1].id.object])
        panels.move(by: 5, in: session, adds: true)
        #expect(panels.currentRow == rows[2].id && session.selection == Set(rows.dropFirst().map(\.id.object)))
        panels.move(by: -9, in: session, adds: false)
        #expect(panels.currentRow == layer.id)
        panels.setOpen(false, in: session)
        #expect(panels.rows(of: session).count == 1)
        // A row that is gone counts as none: the next key starts at the top.
        panels.currentRow = rows[2].id
        panels.move(by: 1, in: session, adds: false)
        #expect(panels.currentRow == layer.id)
    }
}
