// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import RadiantGeometry

/// The side a view shows the map from.
enum ViewKind: Hashable, CaseIterable, Identifiable {
    /// As someone in the map sees it.
    case perspective

    /// From above.
    case top

    /// From the front, along the map's y axis.
    case front

    /// From the side, along the map's x axis.
    case side

    var id: Self { self }

    /// The name in the menus.
    var title: String {
        switch self {
        case .perspective: "Perspective"
        case .top: "Top"
        case .front: "Front"
        case .side: "Side"
        }
    }

    /// The axis a flat view looks along, or `nil` for the 3D view.
    var axis: FlatAxis? {
        switch self {
        case .perspective: nil
        case .top: .top
        case .front: .front
        case .side: .side
        }
    }
}

/// How many views the window shows.
enum ViewArrangement: Hashable {
    /// One view that fills the window.
    case one

    /// Two above two.
    case four

    /// The width of the line between two views, in points.
    static let gap: CGFloat = 2

    /// Returns where the views are.
    ///
    /// - Parameter size: The window's size in points.
    /// - Returns: Each view's frame from the top left: first the upper row, then the lower one.
    func frames(in size: CGSize) -> [CGRect] {
        guard self == .four else { return [CGRect(origin: .zero, size: size)] }
        // Whole points keep the lines sharp.
        let left = ((size.width - Self.gap) / 2).rounded(.down)
        let top = ((size.height - Self.gap) / 2).rounded(.down)
        let columns = [(0, left), (left + Self.gap, size.width - left - Self.gap)]
        let rows = [(0, top), (top + Self.gap, size.height - top - Self.gap)]
        return rows.flatMap { row in
            columns.map { CGRect(x: $0.0, y: row.0, width: max(0, $0.1), height: max(0, row.1)) }
        }
    }
}
