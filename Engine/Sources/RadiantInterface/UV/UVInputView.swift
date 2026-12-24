// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import SwiftUI

/// Takes the mouse for the UV editor, over the picture that ``UVCanvas`` draws.
struct UVInputView: NSViewRepresentable {
    /// How the picture is seen.
    let state: UVViewState

    /// The map's tools.
    let tools: EditorTools

    /// The map's view, which shows each step of a drag.
    let viewport: ViewportNSView?

    func makeNSView(context: Context) -> UVInputNSView { UVInputNSView(state: state, tools: tools) }

    func updateNSView(_ view: UVInputNSView, context: Context) { view.viewport = viewport }
}

/// The view that ``UVInputView`` shows, which draws nothing.
final class UVInputNSView: NSView {
    /// How the picture is seen.
    private let state: UVViewState

    /// The map's tools.
    private let tools: EditorTools

    /// The map's view, or `nil` when there is none to wait for.
    weak var viewport: ViewportNSView?

    /// Where the pointer was last while it moves the view, or `nil`.
    private var panPoint: CGPoint?

    /// Creates the view.
    ///
    /// - Parameters:
    ///   - state: How the picture is seen.
    ///   - tools: The map's tools.
    init(state: UVViewState, tools: EditorTools) {
        self.state = state
        self.tools = tools
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("The view isn't made from a file") }

    override var isFlipped: Bool { true }

    override func mouseDown(with event: NSEvent) {
        // The keys go to the map, where Escape ends the drag, and a number that is being typed is done.
        if let viewport { unsafe window?.makeFirstResponder(viewport) }
        let point = convert(event.locationInWindow, from: nil)
        panPoint = nil
        guard let outline = tools.textureOutline,
            let handle = state.handle(at: point, of: outline, in: bounds.size)
        else {
            panPoint = point
            return
        }
        tools.beginTextureDrag(handle, at: state.camera.place(at: point, in: bounds.size), grid: state.grid)
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let last = panPoint {
            pan(by: SIMD2(point.x - last.x, point.y - last.y))
            panPoint = point
            return
        }
        var modifiers: DragModifiers = []
        if event.modifierFlags.contains(.shift) { modifiers.insert(.straight) }
        if event.modifierFlags.contains(.command) { modifiers.insert(.free) }
        let place = state.camera.place(at: point, in: bounds.size)
        let step = { [tools, modifiers] in tools.dragTexture(to: place, modifiers: modifiers) }
        if let viewport { viewport.follow(step) } else { step() }
    }

    override func mouseUp(with event: NSEvent) {
        if panPoint == nil {
            viewport?.followPointer()
            tools.release()
            viewport?.wake()
        }
        panPoint = nil
    }

    override func scrollWheel(with event: NSEvent) {
        let move = SIMD2<Double>(event.scrollingDeltaX, event.scrollingDeltaY)
        let isTrackpad = event.hasPreciseScrollingDeltas
        if isTrackpad, !event.modifierFlags.contains(.command) {
            pan(by: move)
        } else {
            zoom(by: exp(move.y * (isTrackpad ? 0.01 : 0.12)), with: event)
        }
    }

    override func magnify(with event: NSEvent) { zoom(by: 1 + event.magnification, with: event) }

    /// Moves the picture with the pointer.
    ///
    /// - Parameter move: How far, in points.
    private func pan(by move: SIMD2<Double>) { state.camera.center -= move / state.camera.tile }

    /// Comes nearer to the place under the pointer, or goes back from it.
    ///
    /// - Parameters:
    ///   - factor: How many times larger the picture is seen.
    ///   - event: The event with the pointer's place.
    private func zoom(by factor: Double, with event: NSEvent) {
        state.camera.zoom(by: factor, around: convert(event.locationInWindow, from: nil), in: bounds.size)
    }
}
