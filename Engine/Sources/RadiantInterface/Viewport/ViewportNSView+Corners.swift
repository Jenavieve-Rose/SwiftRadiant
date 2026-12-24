// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGeometry

extension ViewportNSView {
    /// Takes the corners or edges under the pointer.
    ///
    /// With Shift they are added to those that were chosen, or let go. A press beside all of them first lets go of what
    /// was chosen, and only the next one selects something else.
    ///
    /// - Parameters:
    ///   - pointer: The pointer's place in the map.
    ///   - point: Its place in the window.
    ///   - index: The view's position.
    ///   - modifiers: The keys that are held.
    /// - Returns: `false` when the press is for something else.
    func pressCorner(
        at pointer: PointerPlace, point: CGPoint, in index: Int, modifiers: NSEvent.ModifierFlags
    ) -> Bool {
        let tools = scene.tools
        let found = Set(labels.corners(at: point, in: index))
        let chosen = tools.chosenHandles
        let adds = modifiers.contains(.shift)
        guard let handle = found.first else {
            guard !chosen.isEmpty, !adds else { return false }
            tools.chosenHandles = []
            wake()
            return true
        }
        if adds {
            tools.chosenHandles = found.isSubset(of: chosen) ? chosen.subtracting(found) : chosen.union(found)
        } else {
            if !found.isSubset(of: chosen) { tools.chosenHandles = found }
            press = LeftPress(
                view: index, point: point, place: pointer, grabbed: handle.place, waitingPicks: nil, corners: found)
        }
        lastClick = nil
        wake()
        return true
    }
}
