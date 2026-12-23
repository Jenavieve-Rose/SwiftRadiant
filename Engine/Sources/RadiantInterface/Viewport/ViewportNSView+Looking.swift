// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantRenderer
import simd

extension ViewportNSView {
    /// How far the viewer turns for each point the pointer moves, in degrees.
    private static let turnSpeed = 0.18

    // MARK: Looking around

    override func rightMouseDown(with event: NSEvent) { beginDrag(with: event, isMiddle: false) }

    override func otherMouseDown(with event: NSEvent) { beginDrag(with: event, isMiddle: true) }

    override func rightMouseDragged(with event: NSEvent) { continueDrag(with: event) }

    override func otherMouseDragged(with event: NSEvent) { continueDrag(with: event) }

    override func rightMouseUp(with event: NSEvent) { endDrag() }

    override func otherMouseUp(with event: NSEvent) { endDrag() }

    /// Begins to turn or move a view.
    ///
    /// - Parameters:
    ///   - event: The press of the button.
    ///   - isMiddle: A Boolean value that indicates whether it is the middle button.
    private func beginDrag(with event: NSEvent, isMiddle: Bool) {
        unsafe window?.makeFirstResponder(self)
        guard drag == nil, let (index, _, _) = view(of: event) else { return }
        if state.active != index { state.active = index }
        if state.kinds[index] == .perspective, !isMiddle {
            drag = .look
            NSCursor.hide()
            CGAssociateMouseAndMouseCursorPosition(0)
        } else {
            drag = .pan(index)
            NSCursor.closedHand.push()
        }
    }

    /// Goes on with a drag.
    ///
    /// - Parameter event: The move.
    private func continueDrag(with event: NSEvent) {
        let move = SIMD2<Double>(event.deltaX, event.deltaY)
        switch drag {
        case .look: turn(by: move * Self.turnSpeed)
        case .pan(let index): pan(index, by: move)
        case nil: return
        }
        wake()
    }

    /// Ends a drag and gives the pointer back.
    func endDrag() {
        switch drag {
        case .look:
            CGAssociateMouseAndMouseCursorPosition(1)
            NSCursor.unhide()
        case .pan: NSCursor.pop()
        case nil: break
        }
        drag = nil
    }

    /// Turns the 3D view's viewer.
    ///
    /// - Parameter angles: How far to the right and down, in degrees.
    private func turn(by angles: SIMD2<Double>) {
        state.camera.yaw = (state.camera.yaw - angles.x).truncatingRemainder(dividingBy: 360)
        state.camera.pitch -= angles.y
    }

    /// Moves a view so that the map follows the pointer.
    ///
    /// - Parameters:
    ///   - index: The view's position.
    ///   - move: How far, in points to the right and down.
    private func pan(_ index: Int, by move: SIMD2<Double>) {
        if let axis = state.kinds[index].axis {
            state[axis].center += SIMD2(-move.x, move.y) / state[axis].scale
        } else {
            state.camera.position += state.camera.right * -move.x + state.camera.up * move.y
        }
    }

    // MARK: Trackpad and wheel

    override func scrollWheel(with event: NSEvent) {
        guard let (index, size, place) = view(of: event) else { return }
        let move = SIMD2<Double>(event.scrollingDeltaX, event.scrollingDeltaY)
        let isTrackpad = event.hasPreciseScrollingDeltas
        if let axis = state.kinds[index].axis {
            if isTrackpad, !event.modifierFlags.contains(.command) {
                pan(index, by: move)
            } else {
                state[axis].zoom(by: exp(move.y * (isTrackpad ? 0.01 : 0.12)), around: place, size: size)
            }
        } else if !isTrackpad {
            state.camera.position += state.camera.forward * (move.y * 24)
        } else if event.modifierFlags.contains(.option) {
            pan(index, by: move)
        } else {
            turn(by: -move * Self.turnSpeed)
        }
        wake()
    }

    override func magnify(with event: NSEvent) {
        guard let (index, size, place) = view(of: event) else { return }
        if let axis = state.kinds[index].axis {
            state[axis].zoom(by: 1 + event.magnification, around: place, size: size)
        } else {
            state.camera.position += state.camera.forward * (event.magnification * 600)
        }
        wake()
    }
}
