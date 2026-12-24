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
    /// An open map in a window that isn't on the screen.
    @MainActor
    final class Window {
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
            view = ViewportNSView(scene: scene, state: model.state, labels: model.labels) { target, adds in
                guard let owner else { return }
                owner.target = target
                owner.scene.tools.select(target?.id, in: owner.scene.shapes, adds: adds)
            }
            view.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
            window.contentView = view
            owner = self
            let workspace = try TemporaryWorkspace()
            try workspace.write(Data(), to: "base/maps/a.map")
            let files = try GameFiles(
                folders: GameFolders(roots: [workspace.root], games: ["base"], archives: .tenPacks))
            // Opening a map moves the viewer, and these tests count on where it is at first.
            let camera = model.state.camera
            model.show(scene, files: files)
            model.state.camera = camera
            model.viewport = view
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
        @discardableResult
        func click(_ x: Double, _ y: Double) throws -> MapDocument.ObjectID? {
            try mouse(.leftMouseDown, x, y)
            try mouse(.leftMouseUp, x, y)
            return target?.id
        }

        /// Sends an event of the mouse.
        ///
        /// - Parameters:
        ///   - type: The event.
        ///   - x: How far from the left.
        ///   - y: How far from the top.
        ///   - modifiers: The keys that are held.
        ///   - clicks: Which click in a row it is.
        /// - Throws: An error when this Mac can't do it.
        func mouse(
            _ type: NSEvent.EventType, _ x: Double, _ y: Double, _ modifiers: NSEvent.ModifierFlags = [],
            clicks: Int = 1
        ) throws {
            let event = try #require(
                NSEvent.mouseEvent(
                    with: type, location: NSPoint(x: x, y: 600 - y), modifierFlags: modifiers, timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks,
                    pressure: 1))
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            case .leftMouseUp: view.mouseUp(with: event)
            default: view.mouseMoved(with: event)
            }
        }

        /// Shows the top view alone, a point of the screen for each unit, with the map's origin in the middle.
        func showTop() {
            model.state.kinds[0] = .top
            model.state[.top] = FlatCamera(center: .zero, scale: 1)
        }

        /// Waits until the scene has the newest map, and works the handles out as a frame would.
        func settle() async throws {
            for _ in 0..<500 where scene.shownVersion != scene.session.version {
                try await Task.sleep(for: .milliseconds(2))
            }
            scene.refreshSelection()
            view.updateLabels()
        }

        /// The boxes of the map's brushes.
        var boxes: [MapBox] { brushes.compactMap { scene.shapes[$0]?.box } }

        /// Presses or lets go of a key.
        ///
        /// - Parameters:
        ///   - type: `.keyDown` or `.keyUp`.
        ///   - code: The key's place on the keyboard.
        ///   - modifiers: The keys that are held.
        /// - Throws: An error when this Mac can't do it.
        func key(_ type: NSEvent.EventType, _ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) throws {
            let event = try #require(
                NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: modifiers, timestamp: 0,
                    windowNumber: window.windowNumber,
                    context: nil, characters: "w", charactersIgnoringModifiers: "w", isARepeat: false, keyCode: code))
            if type == .keyDown { view.keyDown(with: event) } else { view.keyUp(with: event) }
        }
    }
}
