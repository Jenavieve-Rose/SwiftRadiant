// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGeometry
import RadiantMap
import RadiantRenderer

/// A way to move what is selected by a step of the grid, as the view in use shows it.
enum NudgeDirection: CaseIterable {
    /// To the left.
    case left

    /// To the right.
    case right

    /// Up in a flat view, and away from the viewer in the 3D view.
    case up

    /// Down in a flat view, and towards the viewer in the 3D view.
    case down

    /// Higher in the map.
    case raise

    /// Lower in the map.
    case lower

    /// Reads an arrow key, with Option for higher and lower.
    ///
    /// - Parameter event: The key.
    init?(_ event: NSEvent) {
        guard event.modifierFlags.isDisjoint(with: [.command, .control]) else { return nil }
        switch (event.keyCode, event.modifierFlags.contains(.option)) {
        case (123, false): self = .left
        case (124, false): self = .right
        case (125, false): self = .down
        case (126, false): self = .up
        case (125, true): self = .lower
        case (126, true): self = .raise
        default: return nil
        }
    }

    /// The name in the menu.
    var title: String {
        switch self {
        case .left: "Left"
        case .right: "Right"
        case .up: "Up or Away"
        case .down: "Down or Closer"
        case .raise: "Higher"
        case .lower: "Lower"
        }
    }
}

extension ViewState {
    /// Returns a step of the grid in a direction, as the view in use shows it.
    ///
    /// - Parameter direction: The direction.
    /// - Returns: The step in the map, along one of its axes.
    func step(_ direction: NudgeDirection) -> MapPoint {
        var step = MapPoint.zero
        let grid = Double(gridStep)
        switch direction {
        case .raise: step.z = grid
        case .lower: step.z = -grid
        case .left, .right, .up, .down:
            let isAcross = direction == .left || direction == .right
            let sign = direction == .right || direction == .up ? grid : -grid
            if let axis = kinds[active].axis {
                step[isAcross ? axis.across : axis.up] = sign
            } else {
                // The axis nearest to where the viewer looks, or to their right.
                let turns = (camera.yaw / 90).rounded() - (isAcross ? 1 : 0)
                let quarter = ((Int(turns) % 4) + 4) % 4
                step[quarter % 2] = quarter < 2 ? sign : -sign
            }
        }
        return step
    }

    /// Returns where pasted objects go: the middle of the view in use.
    ///
    /// - Parameter depth: Where they lie along the axis that a flat view looks along.
    /// - Returns: The place, which in the 3D view is a little before the viewer.
    func pastePlace(depth: MapPoint) -> MapPoint {
        guard let axis = kinds[active].axis else { return camera.position + camera.forward * 256 }
        var place = depth
        place[axis.across] = self[axis].center.x
        place[axis.up] = self[axis].center.y
        return place
    }
}

/// The Edit menu's commands, which the system sends to what has the keys.
extension ViewportNSView: NSMenuItemValidation {
    /// Moves what is selected a step.
    ///
    /// - Parameter direction: The direction.
    func nudge(_ direction: NudgeDirection) {
        scene.tools.nudge(by: state.step(direction))
        wake()
    }

    /// Copies what is selected as map text.
    ///
    /// - Parameter sender: The menu.
    @objc func copy(_ sender: Any?) { put(scene.tools.copiedText()) }

    /// Copies what is selected and removes it.
    ///
    /// - Parameter sender: The menu.
    @objc func cut(_ sender: Any?) { put(scene.tools.cutText()) }

    /// Pastes objects in the middle of the view in use.
    ///
    /// - Parameter sender: The menu.
    @objc func paste(_ sender: Any?) { paste(inPlace: false) }

    /// Removes what is selected.
    ///
    /// - Parameter sender: The menu, or `nil` for the key.
    @objc func delete(_ sender: Any?) {
        if !scene.tools.deleteSelection() { NSSound.beep() }
    }

    /// Pastes objects.
    ///
    /// - Parameter inPlace: Whether they go where they were copied, and not to the middle of the view.
    func paste(inPlace: Bool) {
        do {
            guard let text = pasteboard.string(forType: .string) else { throw PasteError.noObjects }
            let box = scene.selectionBox
            let place = inPlace ? nil : state.pastePlace(depth: box.isEmpty ? .zero : box.center)
            try scene.tools.paste(text, around: place, grid: state.gridStep)
        } catch {
            onPasteProblem(String(describing: error))
        }
        wake()
    }

    /// Puts copied text on the clipboard.
    ///
    /// - Parameter text: The text, or `nil` when there is nothing to copy.
    private func put(_ text: String?) {
        guard let text else { return NSSound.beep() }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        wake()
    }

    /// Says whether a command of the Edit menu can be chosen.
    ///
    /// - Parameter menuItem: The command.
    /// - Returns: `true` if it would do something.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(copy(_:)), #selector(cut(_:)), #selector(delete(_:)): !scene.session.selection.isEmpty
        case #selector(paste(_:)): pasteboard.string(forType: .string) != nil
        default: true
        }
    }
}
