// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_PointLeafnum_r, CM_PointLeafnum, CM_PointContents, CM_TransformedPointContents
// and CM_AreaForPoint, the reference's engine/qcommon/cm_test.c
public import RadiantBSP
public import RadiantFoundation

extension ClipMap {
    /// Returns the leaf that holds a point (`CM_PointLeafnum`).
    ///
    /// A point on a plane goes to the front.
    ///
    /// - Parameter point: The point.
    /// - Returns: The leaf's index.
    public func pointLeaf(_ point: Vector3) -> Int {
        guard !nodes.isEmpty else { return 0 }  // map not loaded
        return pointLeaf(point, fromNode: 0)
    }

    /// Returns the leaf that holds a point, walking down from a node (`CM_PointLeafnum_r`).
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - node: The node to start from.
    /// - Returns: The leaf's index.
    public func pointLeaf(_ point: Vector3, fromNode node: Int) -> Int {
        var number = node
        while number >= 0 {
            let node = nodes[number]
            let plane = planes[node.plane]
            let distance: Float =
                plane.isAxial
                ? point[Int(plane.type)] - plane.distance : plane.normal.dot(point) - plane.distance
            number = distance < 0 ? node.back : node.front
        }
        return -1 - number
    }

    /// Returns the contents of the world or a model at a point (`CM_PointContents`).
    ///
    /// The point is in each brush of the leaf (or the model's leaf) that it is not in front of any side of,
    /// and the contents of all those brushes are combined.
    ///
    /// - Parameters:
    ///   - point: The point, in the model's own frame.
    ///   - model: The model; the world by default.
    ///   - box: The temporary box, read when `model` is ``ClipModelHandle/box``.
    /// - Returns: The combined contents.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    public func pointContents(
        _ point: Vector3, model: ClipModelHandle = .world, box: ClipBox = .initial
    ) throws(EngineError) -> ContentFlags {
        guard !nodes.isEmpty else { return [] }  // map not loaded
        let leaf = model == .world ? leafs[pointLeaf(point, fromNode: 0)] : try self.model(model).leaf
        var contents: ContentFlags = []
        for entry in leaf.leafBrushRange {
            let brush = leafBrushes[entry]
            if isBoxBrush(brush) {
                contents.formUnion(box.contents(at: point))
            } else if brushContains(brushes[brush], point) {
                contents.formUnion(brushes[brush].contents)
            }
        }
        return contents
    }

    /// Returns `true` if a point is in a brush's grown bounds and not in front of any of its sides.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - point: The point.
    /// - Returns: `true` if the point counts as inside.
    private func brushContains(_ brush: ClipBrush, _ point: Vector3) -> Bool {
        guard ClipBounds.contain(mins: brush.mins, maxs: brush.maxs, point: point) else { return false }
        for side in brush.sideRange {
            let plane = planes[brushSides[side].plane]
            if point.dot(plane.normal) > plane.distance { return false }
        }
        return true
    }

    /// Returns the contents of a model moved and turned, at a point (`CM_TransformedPointContents`).
    ///
    /// The point is moved into the model's frame: less the origin, then turned by the angles unless the model
    /// is the box, which never turns.
    ///
    /// - Parameters:
    ///   - point: The point in the world.
    ///   - model: The model.
    ///   - origin: The model's position.
    ///   - angles: The model's pitch, yaw and roll in degrees.
    ///   - box: The temporary box, read when `model` is ``ClipModelHandle/box``.
    /// - Returns: The combined contents.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    public func transformedPointContents(
        _ point: Vector3, model: ClipModelHandle, origin: Vector3, angles: Vector3, box: ClipBox = .initial
    ) throws(EngineError) -> ContentFlags {
        var local = point - origin
        if model != .box, angles.x != 0 || angles.y != 0 || angles.z != 0 {
            let (forward, right, up) = Angles(pitch: angles.x, yaw: angles.y, roll: angles.z).vectors
            let moved = local
            local = Vector3(moved.dot(forward), -moved.dot(right), moved.dot(up))
        }
        return try pointContents(local, model: model, box: box)
    }

    /// Returns the area that holds a point (`CM_AreaForPoint`).
    ///
    /// - Parameter point: The point.
    /// - Returns: The area, or -1 when the point is outside every area.
    public func areaForPoint(_ point: Vector3) -> Int {
        leafs[pointLeaf(point)].area
    }
}
