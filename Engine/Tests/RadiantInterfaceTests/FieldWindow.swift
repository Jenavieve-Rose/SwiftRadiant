// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import SwiftUI
import Testing

/// A window that isn't on the screen, with fields that real key events reach.
final class FieldWindow: NSWindow {
    /// Only the window with the keys can edit a field.
    override var isKeyWindow: Bool { true }

    /// Shows a view.
    ///
    /// - Parameters:
    ///   - view: The view.
    ///   - height: The window's height.
    init(_ view: some View, height: CGFloat = 700) {
        let frame = NSRect(x: 0, y: 0, width: 300, height: height)
        super.init(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: view)
        contentView?.frame = frame
    }

    /// The fields from top to bottom, and from left to right.
    var fields: [NSTextField] {
        /// Returns the fields in a view.
        ///
        /// - Parameter view: The view.
        /// - Returns: The fields.
        func find(in view: NSView) -> [NSTextField] {
            if let field = view as? NSTextField { return field.isEditable ? [field] : [] }
            return view.subviews.flatMap(find)
        }
        let found = contentView.map(find) ?? []
        let places = found.map { ($0, $0.convert($0.bounds, to: nil)) }
        return places.sorted { (-$0.1.midY.rounded(), $0.1.minX) < (-$1.1.midY.rounded(), $1.1.minX) }.map(\.0)
    }

    /// Types.
    ///
    /// - Parameters:
    ///   - text: The letters, or the one that a special key makes.
    ///   - key: The key's place on the keyboard.
    ///   - modifiers: The keys that are held.
    /// - Throws: An error when an event can't be made.
    func type(_ text: String, key: UInt16, modifiers: NSEvent.ModifierFlags = []) throws {
        for letter in text {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                    windowNumber: windowNumber, context: nil, characters: String(letter),
                    charactersIgnoringModifiers: String(letter), isARepeat: false, keyCode: key))
            sendEvent(event)
        }
    }
}

/// The tests that type into windows, one after another: SwiftUI gives the keys to one window at a time.
@Suite("Keyboard", .serialized)
enum KeyboardTests {}

/// Waits until something is so, for twenty seconds at most, as other tests keep every core busy.
///
/// - Parameters:
///   - sourceLocation: Where the test waits.
///   - condition: What to wait for.
/// - Throws: An error when it isn't so in time.
@MainActor
func wait(sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool) async throws {
    for _ in 0..<2000 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
    try #require(condition(), sourceLocation: sourceLocation)
}
