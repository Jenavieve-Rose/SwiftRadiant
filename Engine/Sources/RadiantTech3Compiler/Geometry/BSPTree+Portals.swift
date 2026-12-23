// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: MakeHeadnodePortals, BaseWindingForNode, MakeNodePortal, SplitNodePortals, CalcNodeBounds,
// MakeTreePortals_r and MakeTreePortals, id's q3map/portals.c

import RadiantFoundation

extension BSPTree {
    /// The gap between the tree's bounds and the portals around it (`SIDESPACE`).
    static let sideSpace: Float = 8

    /// The clipping epsilon for a node's base winding (`BASE_WINDING_EPSILON`).
    static let baseWindingEpsilon: Float = 0.001

    /// The clipping epsilon when a node splits its portals (`SPLIT_WINDING_EPSILON`).
    static let splitWindingEpsilon: Float = 0.001

    /// Makes every portal of the tree (`MakeTreePortals`).
    ///
    /// - Parameters:
    ///   - planes: The map's planes.
    ///   - file: The map's file name, for errors.
    /// - Throws: ``MalformedDataError`` when the tree has no volume.
    mutating func makePortals(planes: PlaneSet, file: String) throws(MalformedDataError) {
        try makeHeadPortals(file: file)
        makePortals(node: head, planes: planes)
    }

    /// Adds the outside leaf and the six portals that box the tree in (`MakeHeadnodePortals`).
    ///
    /// - Parameter file: The map's file name, for errors.
    /// - Throws: ``MalformedDataError`` when the box is backwards.
    private mutating func makeHeadPortals(file: String) throws(MalformedDataError) {
        let low = bounds.mins - Self.sideSpace
        let high = bounds.maxs + Self.sideSpace
        guard (0..<3).allSatisfy({ low[$0] < high[$0] }) else {
            throw MalformedDataError(
                file: file, section: "bsp", offset: 0, reason: "the world has no structural brushes")
        }
        outside = add(TreeNode())
        var made: [Int] = Array(repeating: 0, count: 6)
        for axis in 0..<3 {
            for end in 0..<2 {
                var normal = Vec3.zero
                normal[axis] = end == 1 ? -1 : 1
                let distance = end == 1 ? -high[axis] : low[axis]
                portals.append(
                    Portal(normal: normal, distance: distance, winding: Winding(plane: normal, distance: distance)))
                made[end * 3 + axis] = portals.count - 1
                link(portals.count - 1, front: head, back: outside)
            }
        }
        for index in 0..<6 {
            for other in 0..<6 where other != index {
                let cut = portals[made[other]]
                portals[made[index]].winding = portals[made[index]].winding?.chopped(
                    normal: cut.normal, distance: cut.distance, epsilon: GeometryConstants.onEpsilon)
            }
        }
    }

    /// Bounds a node by its portals, then cuts its portal and its children's (`MakeTreePortals_r`).
    ///
    /// - Parameters:
    ///   - node: The node's number.
    ///   - planes: The map's planes.
    private mutating func makePortals(node: Int, planes: PlaneSet) {
        var box = Bounds()
        for portal in nodes[node].portals {
            for point in portals[portal].winding?.points ?? [] { box.add(point) }
        }
        nodes[node].bounds = box
        guard nodes[node].plane != GeometryConstants.leafPlane else { return }
        makePortal(node: node, planes: planes)
        splitPortals(node: node, planes: planes)
        makePortals(node: nodes[node].children[0], planes: planes)
        makePortals(node: nodes[node].children[1], planes: planes)
    }

    /// The node's plane clipped by every parent's (`BaseWindingForNode`).
    ///
    /// - Parameters:
    ///   - node: The node's number.
    ///   - planes: The map's planes.
    /// - Returns: The polygon, or nil when clipped away.
    private func baseWinding(node: Int, planes: PlaneSet) -> Winding? {
        let plane = planes[nodes[node].plane]
        var winding: Winding? = Winding(plane: plane.normal, distance: plane.distance)
        var child = node
        var parent = nodes[node].parent
        while let current = parent, let shape = winding {
            let cut = planes[nodes[current].plane]
            if nodes[current].children[0] == child {
                winding = shape.chopped(normal: cut.normal, distance: cut.distance, epsilon: Self.baseWindingEpsilon)
            } else {
                winding = shape.chopped(normal: -cut.normal, distance: -cut.distance, epsilon: Self.baseWindingEpsilon)
            }
            child = current
            parent = nodes[current].parent
        }
        return winding
    }

    /// Makes the portal on a node's plane between its two children (`MakeNodePortal`).
    ///
    /// - Parameters:
    ///   - node: The node's number.
    ///   - planes: The map's planes.
    private mutating func makePortal(node: Int, planes: PlaneSet) {
        var winding = baseWinding(node: node, planes: planes)
        for portal in nodes[node].portals {
            guard let shape = winding else { break }
            let bounding = portals[portal]
            if bounding.nodes.front == node {
                winding = shape.chopped(
                    normal: bounding.normal, distance: bounding.distance, epsilon: GeometryConstants.clipEpsilon)
            } else {
                winding = shape.chopped(
                    normal: -bounding.normal, distance: -bounding.distance, epsilon: GeometryConstants.clipEpsilon)
            }
        }
        guard let winding, !winding.isTiny else { return }
        let plane = planes[nodes[node].plane]
        portals.append(
            Portal(
                normal: plane.normal, distance: plane.distance, onNode: node, winding: winding,
                isHint: nodes[node].isHint))
        link(portals.count - 1, front: nodes[node].children[0], back: nodes[node].children[1])
    }

    /// Moves or splits the portals bounding a node onto its children (`SplitNodePortals`).
    ///
    /// - Parameters:
    ///   - node: The node's number.
    ///   - planes: The map's planes.
    private mutating func splitPortals(node: Int, planes: PlaneSet) {
        let plane = planes[nodes[node].plane]
        let front = nodes[node].children[0]
        let back = nodes[node].children[1]
        for portal in nodes[node].portals {
            let isFrontSide = portals[portal].nodes.front == node
            let other = across(portal, from: node)
            unlink(portal)
            let parts = portals[portal].winding?.clip(
                normal: plane.normal, distance: plane.distance, epsilon: Self.splitWindingEpsilon)
            let frontPart = parts?.front.flatMap { $0.isTiny ? nil : $0 }
            let backPart = parts?.back.flatMap { $0.isTiny ? nil : $0 }
            func attach(_ number: Int, to child: Int) {
                if isFrontSide {
                    link(number, front: child, back: other)
                } else {
                    link(number, front: other, back: child)
                }
            }
            switch (frontPart, backPart) {
            case (nil, nil): continue
            case (nil, .some): attach(portal, to: back)
            case (.some, nil): attach(portal, to: front)
            case (.some(let kept), .some(let split)):
                var copy = portals[portal]
                copy.winding = split
                portals.append(copy)
                portals[portal].winding = kept
                attach(portal, to: front)
                attach(portals.count - 1, to: back)
            }
        }
        nodes[node].portals = []
    }
}
