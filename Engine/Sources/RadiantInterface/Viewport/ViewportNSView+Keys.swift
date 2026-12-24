// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor

extension ViewportNSView {
    /// The keys that fly, by their place on the keyboard: W A S D, and E and Q for up and down.
    private static let flyKeys: [UInt16: FlyMotion.Direction] = [
        13: .forward, 1: .back, 0: .left, 2: .right, 14: .up, 12: .down,
    ]

    /// The keys that choose a tool: B, C, V, X, F, R, T and G.
    private static let toolKeys: [UInt16: EditorTools.Tool] = [
        11: .draw, 8: .clip, 9: .vertices, 7: .edges, 3: .faces, 15: .rotate, 17: .scale, 5: .shear,
    ]

    /// The keys that do something at once: Escape goes back a step, and Delete and Forward Delete remove.
    private static let (escapeKey, deleteKeys): (UInt16, Set<UInt16>) = (53, [51, 117])

    /// The keys of a cut: Space keeps the other side, and Return and Enter make it.
    private static let (sideKey, cutKeys): (UInt16, Set<UInt16>) = (49, [36, 76])

    /// The H key, which hides what is selected, and with Shift shows it again.
    private static let hideKey: UInt16 = 4

    /// The Tab key.
    private static let tabKey: UInt16 = 48

    // MARK: Keys

    override func selectAll(_ sender: Any?) { onSelectAll() }

    override func keyDown(with event: NSEvent) {
        let isPlain = event.modifierFlags.isDisjoint(with: [.command, .control, .option])
        if isPlain, event.keyCode == Self.tabKey, !event.modifierFlags.contains(.shift) {
            if !event.isARepeat { onTab() }
            return
        }
        if let direction = NudgeDirection(event) {
            nudge(direction)
            return
        }
        if isPlain, !event.isARepeat, act(on: event.keyCode, hasShift: event.modifierFlags.contains(.shift)) { return }
        guard isPlain, let direction = Self.flyKeys[event.keyCode] else {
            super.keyDown(with: event)
            return
        }
        motion.directions.insert(direction)
        motion.isFast = event.modifierFlags.contains(.shift)
        wake()
    }

    /// Does what a key does at once.
    ///
    /// - Parameters:
    ///   - key: The key's place on the keyboard.
    ///   - hasShift: Whether Shift is held.
    /// - Returns: `false` when the key isn't one of these.
    private func act(on key: UInt16, hasShift: Bool) -> Bool {
        let (tools, session) = (scene.tools, scene.session)
        switch key {
        case _ where Self.toolKeys[key] != nil: tools.tool = Self.toolKeys[key] ?? .select
        case Self.sideKey where tools.canClip: tools.switchClipSide()
        case _ where Self.cutKeys.contains(key) && tools.canClip: tools.finishClip(keepsBoth: hasShift)
        case Self.escapeKey:
            if tools.isActing || press != nil {
                endAction()
            } else if !tools.chosenHandles.isEmpty {
                tools.chosenHandles = []
            } else if tools.tool != .select {
                tools.tool = .select
            } else if !tools.leaveGroup() {
                session.selection = []
            }
        case _ where Self.deleteKeys.contains(key): delete(nil)
        case Self.hideKey: if hasShift { session.showAll() } else { session.hideSelection() }
        default: return false
        }
        wake()
        return true
    }

    /// Ends what the pointer is doing with a tool, without a change.
    func endAction() {
        press = nil
        cancelTool()
        wake()
    }

    /// Puts back what a tool's drag has changed.
    func cancelTool() {
        waitingStep = nil
        toolView = nil
        clipDrag = nil
        scene.tools.cancel()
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
