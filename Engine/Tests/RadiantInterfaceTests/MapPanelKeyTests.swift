// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGames
import RadiantMap
import SwiftUI
import Testing

@testable import RadiantInterface

extension KeyboardTests {
    /// The Map panel by keys alone, in a window that isn't on the screen.
    @Suite("The Map panel's keys")
    @MainActor
    struct MapPanelKeyTests {
        /// A window that counts as the one with the keys, as only that one can edit a field.
        private final class KeyWindow: NSWindow {
            override var isKeyWindow: Bool { true }
        }

        /// The key codes of the keys used here.
        private enum Key: UInt16 {
            /// The right arrow.
            case right = 124

            /// The down arrow.
            case down = 125

            /// Escape.
            case escape = 53
        }

        @Test("Find Objects goes to the filter, the arrows go on to the rows, and Escape gives the keys to the views")
        func keys() async throws {
            let session = EditorSession(profile: .profile(for: .quake3))
            try session.edit("Add") { document throws(MapEditError) in
                for name in ["light", "path_corner"] {
                    try document.addEntity(.init(pairs: [.init(key: "classname", value: name)]))
                }
            }
            let model = MapWindowModel(library: GameLibrary(defaults: UserDefaults()))
            let panels = model.panels
            let view = ViewportNSView(scene: try MapScene(session: session), state: model.state, labels: model.labels) {
                _, _ in
            }
            model.viewport = view
            let window = KeyWindow(
                contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered,
                defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            let content = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
            let panel = NSHostingView(
                rootView: MapPanel(model: model, scene: view.scene, panels: panels))
            panel.frame = NSRect(x: 0, y: 0, width: 300, height: 400)
            view.frame = NSRect(x: 300, y: 0, width: 300, height: 400)
            content.subviews = [panel, view]
            window.contentView = content

            panels.findObjects()
            try await wait { !panels.wantsFilter && window.firstResponder is NSTextView }
            try press(.down, in: window)
            try await wait { panels.currentRow != nil && !(window.firstResponder is NSTextView) }
            #expect(session.selection.count == 2)
            try press(.right, in: window)
            try await wait { panels.rows(of: session).count == 3 }
            try press(.down, in: window)
            try await wait { session.selection.count == 1 }
            #expect(panels.currentRow == panels.rows(of: session)[1].id)
            try press(.escape, in: window)
            try await wait { window.firstResponder === view }
        }

        @Test("A new layer waits for its name, which Return takes and Escape leaves as it was")
        func renaming() async throws {
            let session = EditorSession(profile: .profile(for: .quake3))
            let model = MapWindowModel(library: GameLibrary(defaults: UserDefaults()))
            let panels = model.panels
            let scene = try MapScene(session: session)
            let tools = scene.tools
            let window = FieldWindow(MapPanel(model: model, scene: scene, panels: panels))
            defer { window.close() }
            for (typed, isTaken, name) in [("Roof", true, "Roof"), ("Cellar", false, "Layer 1")] {
                panels.startRenaming(try #require(tools.addLayer()), in: session)
                var field: NSTextField? { window.fields.first { $0.stringValue == "Layer 1" } }
                try await wait { field?.currentEditor() != nil }
                field?.currentEditor()?.selectAll(nil)
                try window.type(typed, key: 0)
                try window.type(isTaken ? "\r" : "\u{1B}", key: isTaken ? 36 : 53)
                try await wait { panels.renaming == nil }
                #expect(session.document.layers.last?.name == name)
            }

            try await wait { window.fields.count == 1 }

            // Another layer is added before the name of this one was confirmed.
            panels.startRenaming(try #require(session.document.layers.last).id, in: session)
            var field: NSTextField? { window.fields.first { $0.stringValue == "Layer 1" } }
            try await wait { field?.currentEditor() != nil }
            field?.currentEditor()?.selectAll(nil)
            try window.type("Cellar", key: 0)
            panels.finishEditing()
            #expect(session.document.layers.last?.name == "Cellar" && panels.renaming == nil)
            panels.startRenaming(try #require(tools.addLayer()), in: session)
            try await wait { field?.currentEditor() != nil }
            #expect(session.document.layers.map(\.name) == ["Default Layer", "Roof", "Cellar", "Layer 1"])
        }

        /// Sends a key to a window, down and up.
        ///
        /// - Parameters:
        ///   - key: The key.
        ///   - window: The window.
        /// - Throws: An error when the event can't be made.
        private func press(_ key: Key, in window: NSWindow) throws {
            let characters: [Key: Int] = [
                .right: NSRightArrowFunctionKey, .down: NSDownArrowFunctionKey, .escape: 27,
            ]
            let text = try String(#require(characters[key].flatMap(UnicodeScalar.init).map(Character.init)))
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = try #require(
                    NSEvent.keyEvent(
                        with: type, location: .zero, modifierFlags: key == .escape ? [] : [.function, .numericPad],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil,
                        characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: key.rawValue))
                window.sendEvent(event)
            }
        }

        /// Lets the interface catch up until something is so, for two seconds at most.
        ///
        /// - Parameters:
        ///   - sourceLocation: Where the test waits.
        ///   - isDone: Whether it is so.
        /// - Throws: An error when it isn't so in time.
        private func wait(
            sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool
        ) async throws {
            for _ in 0..<200 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
            try #require(isDone(), sourceLocation: sourceLocation)
        }
    }
}
