// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: bspface_t, SelectSplitPlaneNum, BuildFaceTree_r, FaceBSP, MakeStructuralBspFaceList and
// MakeVisibleBspFaceList, id's q3map/facebsp.c

/// A polygon the tree is cut along (`bspface_t`).
struct BSPFace {
    /// The polygon.
    var winding: Winding

    /// The plane's number, always the even one of its pair.
    var plane: Int

    /// Whether the face is a hint.
    var isHint = false
}

/// Builds a BSP tree from brush faces (`FaceBSP`).
struct FaceTreeBuilder {
    /// The size of the blocks the world is first cut into (`BLOCK_SIZE`).
    static let blockSize: Float = 1024

    /// The surface flag of a hint face (`SURF_HINT`).
    static let hintFlag: UInt32 = 1 << 24

    /// The planes, grown by the block cuts.
    var planes: PlaneSet

    /// The tree being built.
    var tree = BSPTree()

    /// The faces of the structural brushes' sides, or of their visible hulls (`MakeStructuralBspFaceList`,
    /// `MakeVisibleBspFaceList`), in q3map's list order.
    ///
    /// - Parameters:
    ///   - brushes: The world's brushes, in list order.
    ///   - shaders: The shaders, for the hint flag.
    ///   - visibleHulls: Whether to take the visible hulls rather than the whole sides.
    /// - Returns: The faces, the last brush's last side first.
    static func faces(of brushes: [Brush], shaders: ShaderTable, visibleHulls: Bool) -> [BSPFace] {
        var faces: [BSPFace] = []
        for brush in brushes where !brush.isDetail {
            for side in brush.sides {
                guard let winding = visibleHulls ? side.visibleHull : side.winding else { continue }
                let isHint = side.shader.map { shaders[$0].surfaceFlags & hintFlag != 0 } ?? false
                faces.append(BSPFace(winding: winding, plane: side.plane & ~1, isHint: isHint))
            }
        }
        return faces.reversed()
    }

    /// Builds the tree from faces (`FaceBSP`).
    ///
    /// - Parameter faces: The faces, in list order.
    mutating func build(_ faces: [BSPFace]) {
        for face in faces {
            for point in face.winding.points { tree.bounds.add(point) }
        }
        tree.head = tree.add(TreeNode(bounds: tree.bounds))
        build(node: tree.head, faces: faces)
    }

    /// Splits a node by the best plane and recurses into its children (`BuildFaceTree_r`).
    ///
    /// - Parameters:
    ///   - node: The node's number.
    ///   - faces: The faces inside the node, in list order.
    private mutating func build(node: Int, faces: [BSPFace]) {
        guard let (splitPlane, isHint) = selectSplitPlane(node: node, faces: faces) else {
            tree.nodes[node].plane = GeometryConstants.leafPlane
            return
        }
        tree.nodes[node].plane = splitPlane
        tree.nodes[node].isHint = isHint
        let plane = planes[splitPlane]
        let lists = partition(faces, by: splitPlane)
        let children = addChildren(of: node, cutBy: plane)
        tree.nodes[node].children = children
        build(node: children[0], faces: lists.front.reversed())
        build(node: children[1], faces: lists.back.reversed())
    }

    /// Sorts a node's faces into the two sides of its splitting plane, cutting those that cross it.
    ///
    /// Faces on the splitting plane are used up.
    ///
    /// - Parameters:
    ///   - faces: The faces inside the node, in list order.
    ///   - splitPlane: The plane's number.
    /// - Returns: The front and back faces, each in the order met.
    private func partition(_ faces: [BSPFace], by splitPlane: Int) -> (front: [BSPFace], back: [BSPFace]) {
        let plane = planes[splitPlane]
        var lists: (front: [BSPFace], back: [BSPFace]) = ([], [])
        for face in faces where face.plane != splitPlane {
            switch face.winding.side(normal: plane.normal, distance: plane.distance) {
            case .cross:
                let parts = face.winding.clip(
                    normal: plane.normal, distance: plane.distance, epsilon: GeometryConstants.clipEpsilon * 2)
                if let front = parts.front {
                    lists.front.append(BSPFace(winding: front, plane: face.plane, isHint: face.isHint))
                }
                if let back = parts.back {
                    lists.back.append(BSPFace(winding: back, plane: face.plane, isHint: face.isHint))
                }
            case .front: lists.front.append(face)
            case .back: lists.back.append(face)
            case .on: break
            }
        }
        return lists
    }

    /// Adds a node's two children, whose bounds an axial splitting plane narrows.
    ///
    /// - Parameters:
    ///   - node: The node's number.
    ///   - plane: Its splitting plane.
    /// - Returns: The children's numbers, front then back.
    private mutating func addChildren(of node: Int, cutBy plane: GeometryPlane) -> SIMD2<Int> {
        var children = SIMD2<Int>()
        for index in 0..<2 {
            var child = TreeNode(parent: node, bounds: tree.nodes[node].bounds)
            if let axis = (0..<3).first(where: { plane.normal[$0] == 1 }) {
                if index == 0 {
                    child.bounds.mins[axis] = plane.distance
                } else {
                    child.bounds.maxs[axis] = plane.distance
                }
            }
            children[index] = tree.add(child)
        }
        return children
    }

    /// The plane that cuts a node best, with whether it is a hint (`SelectSplitPlaneNum`).
    ///
    /// Nodes wider than a block are first cut on block lines in x and y. Otherwise each distinct face plane
    /// scores five for each face on it and five more when axial, less five for each face it splits.
    ///
    /// - Parameters:
    ///   - node: The node's number.
    ///   - faces: The faces inside the node.
    /// - Returns: The plane's number and whether it came from a hint, or nil when the node is a leaf.
    private mutating func selectSplitPlane(node: Int, faces: [BSPFace]) -> (Int, Bool)? {
        let bounds = tree.nodes[node].bounds
        for axis in 0..<2 {
            let distance = Self.blockSize * (Float(Double(bounds.mins[axis] / Self.blockSize).rounded(.down)) + 1)
            if bounds.maxs[axis] > distance {
                var normal = Vec3.zero
                normal[axis] = 1
                return (planes.find(normal: normal, distance: distance), false)
            }
        }
        var best: (value: Int, face: Int)?
        var tested = Set<Int>()
        for (index, split) in faces.enumerated() where !tested.contains(split.plane) {
            tested.insert(split.plane)
            let plane = planes[split.plane]
            var facing = 0
            var splits = 0
            for check in faces {
                if check.plane == split.plane {
                    facing += 1
                } else if check.winding.side(normal: plane.normal, distance: plane.distance) == .cross {
                    splits += 1
                }
            }
            var value = 5 * facing - 5 * splits
            if plane.type < 3 { value += 5 }
            if value > (best?.value ?? -99999) { best = (value, index) }
        }
        guard let best else { return nil }
        return (faces[best.face].plane, faces[best.face].isHint)
    }
}
