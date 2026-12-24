// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing
import simd

@testable import RadiantInterface

/// The UV editor's view: what is seen, and what the mouse takes hold of (5.4, T5.9).
@MainActor
@Suite("UV editor")
struct UVEditorTests {
    /// The size of the view.
    private static let size = CGSize(width: 280, height: 280)

    /// A map whose box has a chosen face with its whole picture on it.
    private let tools: EditorTools

    /// How the picture is seen.
    private let state = UVViewState()

    /// The view that takes the mouse.
    private let view: UVInputNSView

    /// Its window, which isn't on the screen.
    private let window: NSWindow

    /// Opens the map and the view.
    ///
    /// - Throws: An error when the map can't hold the box.
    init() throws {
        let session = EditorSession(profile: .profile(for: .fakk2))
        let world = try #require(session.document.world?.id)
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            let box = MapBox(minimum: [0, -64, 0], maximum: [128, 0, 64])
            ids = try document.add([.brush(.filling(box, like: nil, format: document.format))], to: world)
        }
        tools = EditorTools(session: session)
        tools.textureFacts = { _ in TextureFacts(size: [128, 64]) }
        session.faces = [MapFaceID(brush: ids[0], index: 0)]
        tools.fitTexture()
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        view = UVInputNSView(state: state, tools: tools)
        view.frame = NSRect(origin: .zero, size: Self.size)
        window.contentView = view
        state.camera.frame(try #require(tools.textureOutline), in: Self.size)
    }

    @Test("The grid has a line for each part that is seen, also where a picture is shifted beyond all numbers")
    func gridLines() {
        #expect(UVCanvas.lines(from: -0.3, to: 0.6, parts: 4) == -1...2)
        #expect(UVCanvas.lines(from: 0.3, to: 0.4, parts: 1).count == 1)
        for place in [1e30, -1e30, .infinity, -.infinity, .nan] {
            #expect(UVCanvas.lines(from: place, to: place, parts: 8).count == 1)
        }
    }

    /// Sends an event of the mouse.
    ///
    /// - Parameters:
    ///   - type: The event.
    ///   - point: The place, from the view's top left.
    ///   - modifiers: The keys that are held.
    /// - Throws: An error when this Mac can't do it.
    private func mouse(
        _ type: NSEvent.EventType, _ point: CGPoint, _ modifiers: NSEvent.ModifierFlags = []
    ) throws {
        let event = try #require(
            NSEvent.mouseEvent(
                with: type, location: NSPoint(x: point.x, y: Self.size.height - point.y), modifierFlags: modifiers,
                timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1))
        switch type {
        case .leftMouseDown: view.mouseDown(with: event)
        case .leftMouseDragged: view.mouseDragged(with: event)
        default: view.mouseUp(with: event)
        }
    }

    /// Drags from one place on the picture to another.
    ///
    /// - Parameters:
    ///   - start: Where the drag begins, in pictures.
    ///   - end: Where it ends.
    ///   - modifiers: The keys that are held.
    /// - Throws: An error when this Mac can't do it.
    private func drag(
        _ start: SIMD2<Double>, _ end: SIMD2<Double>, _ modifiers: NSEvent.ModifierFlags = []
    ) throws {
        // The camera can move with the drag, so both places are found first.
        let points = [start, end].map { state.camera.point(of: $0, in: Self.size) }
        try mouse(.leftMouseDown, points[0], modifiers)
        try mouse(.leftMouseDragged, points[1], modifiers)
        try mouse(.leftMouseUp, points[1], modifiers)
    }

    @Test("The picture has its own proportions, and a place on the screen and on the picture agree")
    func camera() throws {
        let camera = state.camera
        let (low, high) = (camera.point(of: .zero, in: Self.size), camera.point(of: .one, in: Self.size))
        #expect(abs((high.x - low.x) / (high.y - low.y) - 2) < 1e-9)
        for place in [SIMD2(0.0, 0.0), [0.3, -2], [7, 1.5]] {
            let back = camera.place(at: camera.point(of: place, in: Self.size), in: Self.size)
            #expect(max(abs(back.x - place.x), abs(back.y - place.y)) < 1e-9)
        }
        // The wall is in the middle, and the ring around it fits.
        let outline = try #require(tools.textureOutline)
        let middle = camera.point(of: outline.center, in: Self.size)
        #expect(abs(middle.x - 140) < 1e-9 && abs(middle.y - 140) < 1e-9)
        let radius = camera.ringRadius(of: outline)
        #expect(radius > 100 && radius < 140)
    }

    @Test("Zooming keeps the place under the pointer, and has limits")
    func zooming() {
        let point = CGPoint(x: 40, y: 200)
        let before = state.camera.place(at: point, in: Self.size)
        state.camera.zoom(by: 1.7, around: point, in: Self.size)
        let after = state.camera.place(at: point, in: Self.size)
        #expect(max(abs(before.x - after.x), abs(before.y - after.y)) < 1e-9)
        for _ in 0..<100 { state.camera.zoom(by: 0.5, around: point, in: Self.size) }
        #expect(state.camera.scale == UVCamera.scales.lowerBound)
    }

    @Test("A drag on the wall shifts it, on a corner scales it, and on the ring turns it")
    func dragging() throws {
        let outline = try #require(tools.textureOutline)
        let (low, high, middle) = (outline.low, outline.high, outline.center)
        try drag(middle + [0.05, 0], middle + [0.31, 0])
        #expect(tools.session.undoName == "Shift Texture")
        #expect(tools.textureOutline?.low == low + [0.25, 0])
        tools.session.undo()

        try drag(high, high + [0.5, 0.5])
        #expect(tools.session.undoName == "Scale Texture")
        let scaled = try #require(tools.textureOutline)
        #expect(simd_distance(scaled.high, high + [0.5, 0.5]) < 1e-6 && simd_distance(scaled.low, low) < 1e-6)
        tools.session.undo()

        // From the ring's right side to its lower side, away from the handles.
        let radius = state.camera.ringRadius(of: outline)
        let center = state.camera.point(of: middle, in: Self.size)
        try mouse(.leftMouseDown, CGPoint(x: center.x + radius, y: center.y))
        try mouse(.leftMouseDragged, CGPoint(x: center.x, y: center.y + radius))
        #expect(tools.turnedDegrees == 90)
        try mouse(.leftMouseUp, CGPoint(x: center.x, y: center.y + radius))
        #expect(tools.session.undoName == "Rotate Texture")
    }

    @Test("A drag beside the wall moves the view and not the texture")
    func panning() throws {
        let outline = try #require(tools.textureOutline)
        let (version, center) = (tools.session.version, state.camera.center)
        try mouse(.leftMouseDown, CGPoint(x: 6, y: 6))
        try mouse(.leftMouseDragged, CGPoint(x: 26, y: 36))
        try mouse(.leftMouseUp, CGPoint(x: 26, y: 36))
        #expect(tools.session.version == version && tools.textureOutline == outline)
        let moved = (state.camera.center - center) * state.camera.pictureSize * state.camera.scale
        #expect(abs(moved.x + 20) < 1e-9 && abs(moved.y + 30) < 1e-9)
    }

    @Test("The panel opens and closes with the others")
    func panels() {
        let panels = PanelState()
        panels.showsUV = true
        #expect(panels.hasPanels)
        panels.toggleAll()
        #expect(!panels.showsUV)
        panels.toggleAll()
        #expect(panels.showsUV)
    }
}
