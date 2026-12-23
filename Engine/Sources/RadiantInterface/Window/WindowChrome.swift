// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// Sets a map's window up: it asks about unsaved changes before it closes, and shows that there are some.
struct WindowChrome: NSViewRepresentable {
    /// The window's model.
    let model: MapWindowModel

    /// Whether the map has changes that aren't in its file, which puts a dot in the close button.
    let isEdited: Bool

    func makeNSView(context: Context) -> ChromeView {
        ChromeView(model: model)
    }

    func updateNSView(_ view: ChromeView, context: Context) {
        view.isEdited = isEdited
    }

    /// The view that finds the window.
    final class ChromeView: NSView {
        /// Whether the map has changes that aren't in its file.
        var isEdited = false {
            didSet { unsafe window?.isDocumentEdited = isEdited }
        }

        /// The views of every map window.
        static let all = NSHashTable<ChromeView>.weakObjects()

        /// The window's model.
        let model: MapWindowModel

        /// What listens to the window.
        private var observers: [any NSObjectProtocol] = []

        /// Creates the view.
        ///
        /// - Parameter model: The window's model.
        init(model: MapWindowModel) {
            self.model = model
            super.init(frame: .zero)
            Self.all.add(self)
        }

        /// Not available: the view is made in code.
        ///
        /// - Parameter coder: Unused.
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            // NSView's window is an unowned reference; AppKit clears it before the window goes.
            guard let window = unsafe window else { return }
            // A bar of tabs would cover the map's top.
            window.tabbingMode = .disallowed
            // SwiftUI can build a new title bar after this, for which nothing else is sent.
            observe(NSWindow.didUpdateNotification, of: window) { $0.askBeforeClosing() }
            askBeforeClosing()
        }

        /// Closes the window for its close button, after asking about unsaved changes.
        @objc private func closeWindow() {
            guard let window = unsafe window else { return }
            Task { await model.close(window) }
        }

        /// Listens to the window or a view.
        ///
        /// - Parameters:
        ///   - name: What to listen for.
        ///   - object: The window or one of its views.
        ///   - action: What to do.
        private func observe(
            _ name: Notification.Name, of object: NSObject, action: @escaping @MainActor (ChromeView) -> Void
        ) {
            observers.append(
                NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { if let self { action(self) } }
                })
        }

        /// Makes the close button ask about unsaved changes, where it would close the window without a question.
        private func askBeforeClosing() {
            guard let button = unsafe window?.standardWindowButton(.closeButton), button.target !== self else { return }
            button.target = self
            button.action = #selector(closeWindow)
        }
    }
}
