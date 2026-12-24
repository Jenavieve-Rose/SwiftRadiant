// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGeometry
import RadiantMap

extension ViewportNSView {
    /// Goes into the group that the first click of a double-click was on, and selects what was clicked in it.
    ///
    /// A drag that goes on from there moves that alone.
    ///
    /// - Parameters:
    ///   - picks: What lies under the pointer, the nearest first.
    ///   - pointer: The pointer's place in the map.
    ///   - point: Its place in the window.
    ///   - index: The view's position.
    /// - Returns: `false` when it was on no closed group.
    func enterGroup(_ picks: [Pick], at pointer: PointerPlace, point: CGPoint, in index: Int) -> Bool {
        guard let pick = picks.first(where: { $0.id == firstClicked }),
            scene.tools.enterGroup(holding: pick.id, in: scene.shapes)
        else { return false }
        lastClick = nil
        press = LeftPress(
            view: index, point: point, place: pointer, grabbed: self.point(of: pick, under: pointer), waitingPicks: nil)
        wake()
        return true
    }
}
