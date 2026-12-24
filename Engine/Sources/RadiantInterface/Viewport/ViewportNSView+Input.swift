// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import simd

extension ViewportNSView {
    /// How near a line has to be to a click in a flat view, in points.
    static let reach = 5.0

    /// How far the pointer moves with the button down before it is a drag, in points.
    static let dragDistance = 3.0

    /// Returns where an event is in the window, from the top left.
    ///
    /// - Parameter event: The event.
    /// - Returns: The place.
    func point(of event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    /// Returns the view under an event, with the event's place in it.
    ///
    /// - Parameter event: The event.
    /// - Returns: The view's position, its size in points, and the place from −1 to 1 to the right and up.
    func view(of event: NSEvent) -> (index: Int, size: SIMD2<Double>, place: SIMD2<Double>)? {
        let point = point(of: event)
        guard let (index, frame) = state.view(at: point, in: bounds.size), !frame.isEmpty else { return nil }
        return (index, SIMD2(frame.width, frame.height), Self.place(of: point, in: frame))
    }

    /// Returns a place in the window as a place in a view.
    ///
    /// - Parameters:
    ///   - point: The place in the window, from the top left.
    ///   - frame: The view's frame.
    /// - Returns: The place, from −1 to 1 to the right and up, and beyond outside the view.
    static func place(of point: CGPoint, in frame: CGRect) -> SIMD2<Double> {
        SIMD2((point.x - frame.minX) / frame.width * 2 - 1, 1 - (point.y - frame.minY) / frame.height * 2)
    }

    /// Lets go of every key and ends a drag.
    func stopInput() {
        motion.stop()
        endDrag()
        press = nil
        cancelTool()
    }

    // MARK: Clicks

    override func mouseDown(with event: NSEvent) {
        unsafe window?.makeFirstResponder(self)
        if scene.tools.isDragging {
            // The click that ends a drawn brush at its height.
            follow(event)
            finishTool()
            return
        }
        guard let (index, size, place) = view(of: event) else { return }
        if state.active != index { state.active = index }
        guard let pointer = pointerPlace(at: place, in: index, size: size) else { return }
        let point = point(of: event)
        if scene.tools.isConnecting {
            pickTarget(under: pointer, in: index)
            return
        }
        if scene.tools.tool == .draw {
            toolView = index
            let wall = wall(under: pointer)
            scene.tools.beginDraw(at: pointer, on: wall, depth: depth(in: index), grid: state.gridStep)
            return
        }
        if scene.tools.tool == .clip, !scene.session.selection.isEmpty {
            pressClip(at: pointer, point: point, in: index)
            return
        }
        if scene.tools.tool == .faces {
            pressFace(at: pointer, point: point, in: index, modifiers: event.modifierFlags)
            return
        }
        if pressCorner(at: pointer, point: point, in: index, modifiers: event.modifierFlags) { return }
        if pressHandle(at: pointer, point: point, in: index) { return }
        let picks = picks(under: pointer, in: index)
        let adds = event.modifierFlags.contains(.shift)
        if event.clickCount == 2, !adds, enterGroup(picks, at: pointer, point: point, in: index) { return }
        let selected = picks.first { isSelected($0.id) }
        // Pressing something selected may begin a drag, so what is selected changes only when the button comes up.
        let waits = selected != nil && !adds
        if !waits { select(picks, at: point, adds: adds) }
        firstClicked = selected?.id ?? lastClick?.id
        guard !adds, let grabbed = selected ?? picks.first else { return }
        press = LeftPress(
            view: index, point: point, place: pointer, grabbed: self.point(of: grabbed, under: pointer),
            waitingPicks: waits ? picks : nil)
    }

    /// Connects what is selected to the nearest entity under the pointer.
    ///
    /// Without one the wait goes on.
    ///
    /// - Parameters:
    ///   - pointer: The pointer's place in the map.
    ///   - index: The view's position.
    private func pickTarget(under pointer: PointerPlace, in index: Int) {
        for pick in picks(under: pointer, in: index) where scene.tools.isConnecting {
            scene.tools.connect(to: scene.shapes[pick.id]?.owner)
        }
        if scene.tools.isConnecting { NSSound.beep() }
        wake()
    }

    /// Selects the face under the pointer, or copies the selected face's texture to it.
    ///
    /// - Parameters:
    ///   - pointer: The pointer's place in the map.
    ///   - point: Its place in the window.
    ///   - index: The view's position.
    ///   - modifiers: The keys that are held.
    private func pressFace(at pointer: PointerPlace, point: CGPoint, in index: Int, modifiers: NSEvent.ModifierFlags) {
        let session = scene.session
        let adds = modifiers.contains(.shift)
        lastClick = nil
        guard let pick = picks(under: pointer, in: index).first(where: { scene.shapes[$0.id]?.hasTexture == true })
        else {
            if !adds { session.selection = [] }
            return
        }
        guard let face = face(of: pick, under: pointer) else {
            // A patch has one texture, so it is selected as a whole.
            session.selection = adds ? session.selection.symmetricDifference([pick.id]) : [pick.id]
            return
        }
        if modifiers.contains(.option) {
            scene.tools.copyTexture(to: face)
        } else if adds {
            session.faces.formSymmetricDifference([face])
        } else {
            if !session.faces.contains(face) { session.faces = [face] }
            press = LeftPress(
                view: index, point: point, place: pointer, grabbed: self.point(of: pick, under: pointer),
                waitingPicks: nil, face: face)
        }
    }

    /// Returns the face of a brush that is under the pointer.
    ///
    /// - Parameters:
    ///   - pick: The brush.
    ///   - pointer: The pointer's place.
    /// - Returns: The face, or `nil` when there is none.
    private func face(of pick: Pick, under pointer: PointerPlace) -> MapFaceID? {
        var index = pick.face
        if case .flat(let axis, let place) = pointer {
            index = scene.shapes.face(of: pick.id, at: place, in: axis, reach: Self.reach / state[axis].scale)
        }
        return index.map { MapFaceID(brush: pick.id, index: $0) }
    }

    /// Begins to drag a handle or a ring, if there is one under the pointer.
    ///
    /// - Parameters:
    ///   - pointer: The pointer's place in the map.
    ///   - point: Its place in the window.
    ///   - index: The view's position.
    /// - Returns: `false` when there is none.
    private func pressHandle(at pointer: PointerPlace, point: CGPoint, in index: Int) -> Bool {
        let (tools, box, grid) = (scene.tools, scene.selectionBox, state.gridStep)
        if let ring = labels.ring(at: point), ring.view == index {
            ringBox = box
            if tools.tool == .bend {
                tools.beginBend(ring.axis, at: pointer)
            } else {
                tools.beginTurn(ring.axis, of: box, at: pointer)
            }
        } else if let handle = labels.handle(at: point), handle.view == index {
            switch tools.tool {
            case .scale: tools.beginScale(toward: handle.toward, of: box, at: pointer, grid: grid)
            case .shear: tools.beginShear(handle.axis, isHigh: handle.isHigh, of: box, at: pointer, grid: grid)
            default: tools.beginResize(handle.axis, isHigh: handle.isHigh, of: box, at: pointer, grid: grid)
            }
        } else {
            return false
        }
        toolView = index
        return true
    }

    override func mouseDragged(with event: NSEvent) {
        if clipDrag != nil {
            dragClip(with: event)
            return
        }
        if let press {
            let point = point(of: event)
            guard hypot(point.x - press.point.x, point.y - press.point.y) >= Self.dragDistance else { return }
            self.press = nil
            lastClick = nil
            toolView = press.view
            if let face = press.face {
                scene.tools.beginFaceMove(face, at: press.place, grid: state.gridStep)
            } else if let corner = press.corners.first {
                scene.tools.beginCornerMove(corner, at: press.place, grid: state.gridStep)
            } else {
                scene.tools.beginMove(
                    at: press.place, grabbed: press.grabbed, grid: state.gridStep,
                    copies: event.modifierFlags.contains(.option))
            }
        }
        follow(event)
    }

    override func mouseMoved(with event: NSEvent) { follow(event) }

    override func mouseUp(with event: NSEvent) {
        if let press {
            self.press = nil
            if let picks = press.waitingPicks { select(picks, at: press.point, adds: false) }
            if let face = press.face { scene.session.faces = [face] }
            if !press.corners.isEmpty { scene.tools.chosenHandles = press.corners }
            wake()
            return
        }
        if clipDrag != nil {
            followPointer()
            clipDrag = nil
            toolView = nil
            wake()
            return
        }
        guard scene.tools.isDragging else { return }
        finishTool()
    }

    /// Returns where an event is in the map, as a view sees it.
    ///
    /// - Parameters:
    ///   - event: The event, which can be outside the view.
    ///   - index: The view's position.
    /// - Returns: The place, or `nil` when the view isn't shown.
    func pointerPlace(of event: NSEvent, in index: Int) -> PointerPlace? {
        guard let frame = state.frames(in: bounds.size).first(where: { $0.index == index })?.frame else { return nil }
        return pointerPlace(
            at: Self.place(of: point(of: event), in: frame), in: index, size: SIMD2(frame.width, frame.height))
    }

    /// Notes where the pointer is in a tool's drag, for the next frame.
    ///
    /// - Parameter event: The event.
    private func follow(_ event: NSEvent) {
        guard scene.tools.isDragging, let toolView, let place = pointerPlace(of: event, in: toolView) else { return }
        var modifiers: DragModifiers = []
        if event.modifierFlags.contains(.shift) { modifiers.insert(.straight) }
        if event.modifierFlags.contains(.command) { modifiers.formUnion([.vertical, .free]) }
        waitingStep = { [tools = scene.tools, modifiers] in tools.drag(to: place, modifiers: modifiers) }
        wake()
    }

    /// Follows a drag in another view, such as the UV editor.
    ///
    /// - Parameter step: Does what the drag came to. Only the latest is done, once the views show the one before.
    func follow(_ step: @escaping () -> Void) {
        waitingStep = step
        wake()
    }

    /// Hands the pointer's latest place to the tool, once the views show what came of the one before.
    func followPointerWhenReady() {
        if scene.isReadyForStep { followPointer() } else if waitingStep != nil { wake() }
    }

    /// Hands the pointer's latest place to the tool.
    func followPointer() {
        guard let step = waitingStep else { return }
        waitingStep = nil
        step()
    }

    /// Lets go of a tool's drag.
    private func finishTool() {
        followPointer()
        scene.tools.release()
        if !scene.tools.isDragging { toolView = nil }
        wake()
    }
}
