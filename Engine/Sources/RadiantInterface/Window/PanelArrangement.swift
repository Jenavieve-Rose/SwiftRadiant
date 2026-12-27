// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// Where each open panel goes.
///
/// At first the Map is on the left, Compile and the Inspector are on the right with the UV editor beside them, and the
/// browser is in the lower right corner. A panel that the user moved is at its own place, and the others are arranged
/// as if it were closed.
///
/// ```swift
/// let frames = PanelArrangement(area: size, places: places.all, drag: nil).frames(of: open) { kind, room in
///     size(of: kind, in: room)
/// }
/// ```
struct PanelArrangement {
    /// The least height at which Compile and the Inspector fit above the browser.
    ///
    /// In a lower window it is beside them.
    private static let cornerHeight: CGFloat = 690

    /// The room for panels.
    let area: CGSize

    /// The places of the panels that were moved.
    let places: [PanelKind: PanelPlace]

    /// The panel that is being dragged, or `nil`.
    let drag: PanelDrag?

    /// Returns where the panels are.
    ///
    /// - Parameters:
    ///   - open: The open panels.
    ///   - measure: Returns a panel's size in the room that there is for it.
    /// - Returns: The frame of each open panel.
    func frames(of open: [PanelKind], measure: (PanelKind, CGSize) -> CGSize) -> [PanelKind: CGRect] {
        var frames: [PanelKind: CGRect] = [:]
        for kind in open {
            if let drag, drag.kind == kind {
                frames[kind] = drag.frame
            } else if let place = places[kind] {
                let room = CGSize(width: min(kind.width, area.width), height: place.room(in: area))
                let size = measure(kind, room)
                frames[kind] = CGRect(origin: place.origin(of: size, in: area), size: size)
            }
        }
        let others = open.filter { frames[$0] == nil }
        return frames.merging(defaults(of: others, measure: measure)) { moved, _ in moved }
    }

    /// Returns where the panels are that weren't moved.
    ///
    /// - Parameters:
    ///   - open: The panels.
    ///   - measure: Returns a panel's size in the room that there is for it.
    /// - Returns: The frame of each panel.
    private func defaults(of open: [PanelKind], measure: (PanelKind, CGSize) -> CGSize) -> [PanelKind: CGRect] {
        let gap = GlassMetrics.spacing
        var frames: [PanelKind: CGRect] = [:]
        /// Puts a panel with its upper right corner at a point.
        func put(_ kind: PanelKind, right: CGFloat, y: CGFloat, height: CGFloat) {
            guard open.contains(kind) else { return }
            let size = measure(kind, CGSize(width: min(kind.width, right), height: max(0, height)))
            frames[kind] = CGRect(origin: CGPoint(x: right - size.width, y: y), size: size)
        }
        let column = [PanelKind.compile, .inspector].filter(open.contains)
        // The right side of what is beside the column.
        let beside = column.map(\.width).max().map { area.width - $0 - gap } ?? area.width
        let hasCorner = column.isEmpty || area.height >= Self.cornerHeight
        let above = open.contains(.browser) ? area.height - BrowserPanel.height - gap : area.height

        let columnHeight = hasCorner ? above : area.height
        // Compile gets what it needs, but the Inspector keeps its title.
        let least =
            open.contains(.inspector) ? measure(.inspector, CGSize(width: PanelKind.inspector.width, height: 0)) : nil
        put(.compile, right: area.width, y: 0, height: columnHeight - (least.map { $0.height + gap } ?? 0))
        let next = frames[.compile].map { $0.maxY + gap } ?? 0
        put(.inspector, right: area.width, y: next, height: columnHeight - next)
        put(.browser, right: hasCorner ? area.width : beside, y: above + gap, height: BrowserPanel.height)
        put(.uv, right: beside, y: 0, height: above)
        if open.contains(.map) {
            let room = CGSize(width: PanelKind.map.width, height: hasCorner ? area.height : above)
            frames[.map] = CGRect(origin: .zero, size: measure(.map, room))
        }
        return frames
    }
}

/// Lays the panels out over the map as ``PanelArrangement`` says.
///
/// All panels are in one layout, so that one keeps what it shows while it is moved.
struct PanelLayout: Layout {
    /// The name of the coordinate space that the panels' places are in.
    static var space: NamedCoordinateSpace { .named("panels") }

    /// Tells which panel a view is.
    struct Kind: LayoutValueKey {
        /// None.
        static let defaultValue: PanelKind? = nil
    }

    /// The places of the panels that were moved.
    let places: [PanelKind: PanelPlace]

    /// The panel that is being dragged, or `nil`.
    let drag: PanelDrag?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var views: [PanelKind: LayoutSubview] = [:]
        for view in subviews { if let kind = view[Kind.self] { views[kind] = view } }
        let arrangement = PanelArrangement(area: bounds.size, places: places, drag: drag)
        let frames = arrangement.frames(of: PanelKind.allCases.filter { views[$0] != nil }) { kind, room in
            views[kind]?.sizeThatFits(ProposedViewSize(room)) ?? .zero
        }
        for (kind, frame) in frames {
            views[kind]?.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }
}
