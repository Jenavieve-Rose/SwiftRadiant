// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// Sets a map's window up: the map reaches under the title bar, and the window's three buttons sit in the first pill.
struct WindowChrome: NSViewRepresentable {
    /// The width the three buttons take in the pill.
    static let buttonsWidth: CGFloat = 74

    /// The middle of the first button, from the window's top left.
    fileprivate static let firstButton = CGPoint(x: 30, y: 32)

    /// The window's model.
    let model: MapWindowModel

    /// The window's title, whose change makes AppKit lay the title bar out again.
    let title: String

    /// Whether the map has changes that aren't in its file, which puts a dot in the close button.
    let isEdited: Bool

    /// Gets whether the window fills the screen.
    @Binding var isFullScreen: Bool

    func makeNSView(context: Context) -> ChromeView {
        ChromeView(model: model) { isFullScreen = $0 }
    }

    func updateNSView(_ view: ChromeView, context: Context) {
        view.isEdited = isEdited
        view.title = title
    }

    /// The view that finds the window and follows its size.
    final class ChromeView: NSView {
        /// Whether the map has changes that aren't in its file.
        var isEdited = false {
            didSet { unsafe window?.isDocumentEdited = isEdited }
        }

        /// The window's title.
        var title = "" {
            didSet {
                guard title != oldValue else { return }
                // The title bar changes after this update, and a window in the background is told of nothing else.
                Task { placeButtons() }
            }
        }

        /// The views of every map window.
        static let all = NSHashTable<ChromeView>.weakObjects()

        /// The window's model.
        let model: MapWindowModel

        /// Takes whether the window fills the screen.
        private let onFullScreen: (Bool) -> Void

        /// The title bar whose frame is followed.
        private weak var followed: NSView?

        /// The close button whose frame is followed.
        private weak var followedButton: NSView?

        /// Whether the buttons are being placed, which changes the frames this follows.
        private var isPlacing = false

        /// What listens to the window.
        private var observers: [any NSObjectProtocol] = []

        /// Creates the view.
        ///
        /// - Parameters:
        ///   - model: The window's model.
        ///   - onFullScreen: Takes whether the window fills the screen.
        init(model: MapWindowModel, onFullScreen: @escaping (Bool) -> Void) {
            self.model = model
            self.onFullScreen = onFullScreen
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
            followed = nil
            followedButton = nil
            // NSView's window is an unowned reference; AppKit clears it before the window goes.
            guard let window = unsafe window else { return }
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = false
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarSeparatorStyle = .none
            // A bar of tabs would cover the pills.
            window.tabbingMode = .disallowed
            observe(NSWindow.didResizeNotification, of: window) { $0.placeButtons() }
            observe(NSWindow.didBecomeKeyNotification, of: window) { $0.placeButtons() }
            // SwiftUI can build a new title bar after this, for which nothing else is sent.
            observe(NSWindow.didUpdateNotification, of: window) { $0.placeButtons() }
            observe(NSWindow.didChangeOcclusionStateNotification, of: window) { $0.placeButtons() }
            observe(NSWindow.willEnterFullScreenNotification, of: window) { $0.onFullScreen(true) }
            observe(NSWindow.didExitFullScreenNotification, of: window) {
                $0.onFullScreen(false)
                $0.placeButtons()
            }
            placeButtons()
        }

        /// Closes the window for its close button, after asking about unsaved changes.
        @objc private func closeWindow() {
            guard let window = unsafe window else { return }
            Task { await model.close(window) }
        }

        override func layout() {
            super.layout()
            placeButtons()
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

        /// Puts the window's three buttons in the first pill.
        ///
        /// AppKit puts them back whenever it lays the title bar out, so this follows the title bar's frame too.
        private func placeButtons() {
            guard !isPlacing, let window = unsafe window, !window.styleMask.contains(.fullScreen),
                let first = window.standardWindowButton(.closeButton), let bar = unsafe first.superview,
                let container = unsafe bar.superview, let frame = unsafe container.superview
            else { return }
            // The button would close the window without a question.
            first.target = self
            first.action = #selector(closeWindow)
            isPlacing = true
            defer { isPlacing = false }
            if followed !== container || followedButton !== first {
                followed = container
                followedButton = first
                for view in [container, bar, first] {
                    view.postsFrameChangedNotifications = true
                    observe(NSView.frameDidChangeNotification, of: view) { $0.placeButtons() }
                }
            }
            // The title bar has to reach as far down as the buttons, or they can't be clicked.
            let height = WindowChrome.firstButton.y * 2
            let top = NSRect(x: 0, y: frame.bounds.height - height, width: frame.bounds.width, height: height)
            if container.frame != top { container.frame = top }
            let shift = WindowChrome.firstButton.x - first.frame.midX
            for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                guard let button = window.standardWindowButton(kind) else { continue }
                let origin = NSPoint(x: button.frame.minX + shift, y: (bar.bounds.height - button.frame.height) / 2)
                if button.frame.origin != origin { button.setFrameOrigin(origin) }
            }
        }
    }
}
