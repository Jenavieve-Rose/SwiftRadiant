// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGames
import SwiftUI
import Testing

@testable import RadiantInterface

/// The map's window: its close button, its menus' keys and its numbers.
@Suite("The map's window")
@MainActor
struct MapWindowTests {
    /// Makes a window that isn't on the screen.
    ///
    /// - Parameter size: The size of its contents.
    /// - Returns: The window, which the caller closes.
    private func makeWindow(size: CGSize) -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test("The close button asks about unsaved changes, also after macOS has built a new title bar")
    func closeButton() throws {
        let window = makeWindow(size: CGSize(width: 400, height: 300))
        defer { window.close() }
        let view = WindowChrome.ChromeView(model: MapWindowModel(library: GameLibrary(defaults: UserDefaults())))
        window.contentView?.addSubview(view)
        #expect(window.standardWindowButton(.closeButton)?.target === view)
        // What a new title bar leaves: a button that closes without a question.
        window.standardWindowButton(.closeButton)?.target = window
        window.update()
        #expect(window.standardWindowButton(.closeButton)?.target === view)
    }

    @Test("The Tools menu has the keys that the views use")
    func toolKeys() {
        let keys = EditorTools.Tool.mainTools.map { $0.key?.character }
        #expect(keys == [nil, "b", "c", "v", "x", "f", "r", "t", "g"])
    }

    @Test(
        "A place of minus zero is written as 0",
        arguments: [(-0.0, "0"), (-0.001, "0"), (-1.5, "-1.5"), (1_024, "1024")])
    func numbers(value: Double, text: String) {
        #expect(NumbersRow.text(value) == text)
    }
}
