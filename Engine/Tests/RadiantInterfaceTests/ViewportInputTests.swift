// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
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
    /// An open map in a window that isn't on the screen.
    @MainActor
    private final class Window {
        /// The window's model.
        let model = MapWindowModel(library: GameLibrary(defaults: UserDefaults()))

        /// The map as it is drawn.
        let scene: MapScene

        /// The map's view.
        let view: ViewportNSView

        /// What was clicked last.
        var target: ClickTarget?

        /// The window.
        private let window: NSWindow

        /// The task that follows the map.
        private var following: Task<Void, Never>?

        /// Opens a map with two brushes ahead of the viewer, one behind the other.
        init() async throws {
            let session = EditorSession(profile: GameProfile.profile(for: .quake3))
            let world = try #require(session.document.world?.id)
            try session.edit("Add") { document throws(MapEditError) in
                try document.add([Self.box(at: 64), Self.box(at: 128)], to: world)
            }
            scene = try MapScene(session: session)
            window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered,
                defer: false)
            window.isReleasedWhenClosed = false
            weak var owner: Window?
            view = ViewportNSView(scene: scene, state: model.state, labels: model.labels) { target, _ in
                owner?.target = target
            }
            view.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
            window.contentView = view
            owner = self
            let workspace = try TemporaryWorkspace()
            try workspace.write(Data(), to: "base/maps/a.map")
            let files = try GameFiles(
                folders: GameFolders(roots: [workspace.root], games: ["base"], archives: .tenPacks))
            following = Task { [scene] in await scene.follow(files: files, addOn: nil) }
            while !scene.hasShapes { try await Task.sleep(for: .milliseconds(2)) }
        }

        isolated deinit {
            following?.cancel()
            window.close()
        }

        /// Makes a box of 16 units on the x axis.
        ///
        /// - Parameter x: Its middle.
        /// - Returns: The brush.
        private static func box(at x: Double) -> MapDocument.Primitive {
            let (low, high) = (MapPoint(x - 8, -8, -8), MapPoint(x + 8, 8, 8))
            let points: [[MapPoint]] = [
                [[low.x, high.y, high.z], [high.x, high.y, high.z], [high.x, low.y, high.z]],
                [[high.x, low.y, low.z], [high.x, high.y, low.z], [low.x, high.y, low.z]],
                [[high.x, low.y, high.z], [high.x, high.y, high.z], [high.x, high.y, low.z]],
                [[low.x, high.y, low.z], [low.x, high.y, high.z], [low.x, low.y, high.z]],
                [[high.x, high.y, low.z], [high.x, high.y, high.z], [low.x, high.y, high.z]],
                [[low.x, low.y, high.z], [high.x, low.y, high.z], [high.x, low.y, low.z]],
            ]
            return .brush(
                MapDocument.Brush(
                    faces: points.map {
                        MapDocument.Face(
                            points: MapPlanePoints($0[0], $0[1], $0[2]), texture: "wall",
                            projection: .standard(MapTextureProjection(shift: .zero, rotation: 0, scale: .one)))
                    }))
        }

        /// The brushes in the order they were added.
        var brushes: [MapDocument.ObjectID] { scene.session.document.world.map { $0.primitives.map(\.id) } ?? [] }

        /// Clicks.
        ///
        /// - Parameters:
        ///   - x: How far from the left.
        ///   - y: How far from the top.
        /// - Returns: What was found.
        /// - Throws: An error when this Mac can't do it.
        func click(_ x: Double, _ y: Double) throws -> MapDocument.ObjectID? {
            let event = try #require(
                NSEvent.mouseEvent(
                    with: .leftMouseDown, location: NSPoint(x: x, y: 600 - y), modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            view.mouseDown(with: event)
            return target?.id
        }

        /// Presses or lets go of a key.
        ///
        /// - Parameters:
        ///   - type: `.keyDown` or `.keyUp`.
        ///   - code: The key's place on the keyboard.
        /// - Throws: An error when this Mac can't do it.
        func key(_ type: NSEvent.EventType, _ code: UInt16) throws {
            let event = try #require(
                NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                    context: nil, characters: "w", charactersIgnoringModifiers: "w", isARepeat: false, keyCode: code))
            if type == .keyDown { view.keyDown(with: event) } else { view.keyUp(with: event) }
        }
    }

    @Test("A click finds the nearest brush, a second one what is behind it, and one beside them nothing")
    func clicking() async throws {
        let window = try await Window()
        let brushes = window.brushes
        #expect(try window.click(400, 300) == brushes[0])
        #expect(try window.click(400, 300) == brushes[1])
        #expect(try window.click(400, 300) == brushes[0])
        #expect(try window.click(20, 20) == nil)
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
}
