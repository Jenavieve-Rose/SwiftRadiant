// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import simd

/// What a drag with the right or the middle button does.
enum ViewportDrag {
    /// Turns the 3D view's viewer. The pointer is hidden and stays where it is.
    case look

    /// Moves a view's viewer sideways, by the view's position.
    case pan(Int)
}

/// Something that was clicked.
struct ClickTarget: Equatable {
    /// The place in the window.
    let point: CGPoint

    /// The object.
    let id: MapDocument.ObjectID

    /// How far down in what lies under the pointer the object is.
    let depth: Int
}

extension ViewportNSView {
    /// How far the viewer turns for each point the pointer moves, in degrees.
    private static let turnSpeed = 0.18

    /// How near a line has to be to a click in a flat view, in points.
    private static let reach = 5.0

    /// The keys that fly, by their place on the keyboard: W A S D, and E and Q for up and down.
    private static let flyKeys: [UInt16: FlyMotion.Direction] = [
        13: .forward, 1: .back, 0: .left, 2: .right, 14: .up, 12: .down,
    ]

    /// The Tab key.
    private static let tabKey: UInt16 = 48

    /// Returns where an event is in the window, from the top left.
    ///
    /// - Parameter event: The event.
    /// - Returns: The place.
    private func point(of event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    /// Returns the view under an event, with the event's place in it.
    ///
    /// - Parameter event: The event.
    /// - Returns: The view's position, its size in points, and the place from −1 to 1 to the right and up.
    private func view(of event: NSEvent) -> (index: Int, size: SIMD2<Double>, place: SIMD2<Double>)? {
        let point = point(of: event)
        guard let (index, frame) = state.view(at: point, in: bounds.size), !frame.isEmpty else { return nil }
        let place = SIMD2<Double>(
            (point.x - frame.minX) / frame.width * 2 - 1, 1 - (point.y - frame.minY) / frame.height * 2)
        return (index, SIMD2(frame.width, frame.height), place)
    }

    /// Lets go of every key and ends a drag.
    func stopInput() {
        motion.stop()
        endDrag()
    }

    // MARK: Clicks

    override func mouseDown(with event: NSEvent) {
        unsafe window?.makeFirstResponder(self)
        guard let (index, size, place) = view(of: event) else { return }
        if state.active != index { state.active = index }
        let picks: [Pick]
        if let axis = state.kinds[index].axis {
            let camera = state[axis]
            picks = scene.picks(
                at: camera.point(at: place, size: size), in: axis, reach: Self.reach / camera.scale)
        } else {
            let ray = state.camera.ray(through: place, aspect: size.x / size.y)
            picks = ray.map { scene.picks(along: $0, helpers: state.showsHelpers) } ?? []
        }
        select(picks, at: point(of: event), adds: event.modifierFlags.contains(.shift))
    }

    /// Selects the nearest of what lies under the pointer, or on a second click in the same place what is behind it.
    ///
    /// - Parameters:
    ///   - picks: What lies there, the nearest first.
    ///   - point: The place.
    ///   - adds: A Boolean value that indicates whether the rest stays selected.
    private func select(_ picks: [Pick], at point: CGPoint, adds: Bool) {
        var ids: [MapDocument.ObjectID] = []
        for pick in picks where !ids.contains(pick.id) { ids.append(pick.id) }
        var depth = 0
        if !adds, let last = lastClick, abs(last.point.x - point.x) < 3, abs(last.point.y - point.y) < 3, ids.count > 1
        {
            depth = (last.depth + 1) % ids.count
        }
        let target = ids.isEmpty ? nil : ClickTarget(point: point, id: ids[depth], depth: depth)
        lastClick = adds ? nil : target
        onSelect(target, adds)
    }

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
    private func endDrag() {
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

    // MARK: Keys

    override func selectAll(_ sender: Any?) { onSelectAll() }

    override func keyDown(with event: NSEvent) {
        let isPlain = event.modifierFlags.isDisjoint(with: [.command, .control, .option])
        if isPlain, event.keyCode == Self.tabKey, !event.modifierFlags.contains(.shift) {
            if !event.isARepeat { onTab() }
            return
        }
        guard isPlain, let direction = Self.flyKeys[event.keyCode] else {
            super.keyDown(with: event)
            return
        }
        motion.directions.insert(direction)
        motion.isFast = event.modifierFlags.contains(.shift)
        wake()
    }

    override func keyUp(with event: NSEvent) {
        guard let direction = Self.flyKeys[event.keyCode] else {
            super.keyUp(with: event)
            return
        }
        motion.directions.remove(direction)
    }

    override func flagsChanged(with event: NSEvent) {
        motion.isFast = event.modifierFlags.contains(.shift)
        super.flagsChanged(with: event)
    }
}
