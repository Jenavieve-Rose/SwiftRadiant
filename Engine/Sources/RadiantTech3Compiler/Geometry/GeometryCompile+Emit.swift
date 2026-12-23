// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: EmitShader, EmitBrushes, BeginModel, EmitLeaf, EmitDrawNode_r and EndModel, id's q3map/writebsp.c

import RadiantBSP

extension GeometryCompile {
    /// The output number of a shader record (`EmitShader`).
    ///
    /// Ritual's compiler writes one record for each name with each set of flags it is used with, the flags
    /// including the face's own `+surfaceparm` and `-surfaceparm` settings. The record's subdivisions are not
    /// the shader's `tesssize` but 0, or for a patch its own subdivisions cut to a whole number, so a patch gets
    /// a record of its own: in `homes2evil.bsp` the water shaders' records have 0 where `tesssize` is 128, and
    /// every patch's record has the whole part of its surface's subdivisions (75 with 4, 12 with 14 from
    /// 14.18, 10 with 175 from 175.34 and so on).
    ///
    /// - Parameters:
    ///   - shader: The shader's index in the table.
    ///   - subdivisions: The record's subdivisions.
    /// - Returns: The record's number.
    mutating func emitShader(_ shader: Int, subdivisions: Int = 0) -> Int {
        let info = shaders[shader]
        let key = "\(info.name.lowercased())\u{0}\(info.surfaceFlags)\u{0}\(info.contents)\u{0}\(subdivisions)"
        if let number = shaderRecords[key] { return number }
        bsp.shaders.append(
            BSPShader(
                name: info.name, surfaceFlags: SurfaceFlags(rawValue: info.surfaceFlags),
                contentFlags: ContentFlags(rawValue: info.contents), subdivisions: subdivisions))
        shaderRecords[key] = bsp.shaders.count - 1
        return bsp.shaders.count - 1
    }

    /// Starts an inline model: its bounds, first surface and first brush, then writes its brushes
    /// (`BeginModel`, `EmitBrushes`).
    ///
    /// - Parameter entity: The entity's number.
    /// - Returns: The model record so far.
    mutating func beginModel(entity: Int) -> BSPModel {
        var bounds = Bounds()
        for brush in entities[entity].brushes where !brush.sides.isEmpty {
            bounds.add(brush.bounds.mins)
            bounds.add(brush.bounds.maxs)
        }
        for patch in entities[entity].patches {
            for vertex in patch.mesh.verts { bounds.add(vertex.xyz) }
        }
        let model = BSPModel(
            mins: bounds.mins, maxs: bounds.maxs, firstSurface: bsp.surfaces.count, surfaceCount: 0,
            firstBrush: bsp.brushes.count, brushCount: 0)
        for brush in entities[entity].brushes { emitBrush(brush) }
        return model
    }

    /// Writes a brush and its sides but the generated back sides (`EmitBrushes`).
    ///
    /// The brush record takes the content shader's name, the flags of the sides after the first and the
    /// brush's contents, as Ritual's compiler writes them; a bevel side has the shader it was given.
    ///
    /// - Parameter brush: The brush.
    private mutating func emitBrush(_ brush: Brush) {
        let first = brush.contentShader ?? 0
        let record = shaders.variant(of: first, surfaceFlags: brush.surfaceFlags, contents: brush.contents)
        let brushShader = emitShader(record)
        let firstSide = bsp.brushSides.count
        for side in brush.sides where !side.isBackSide {
            var shader = side.shader ?? first
            if brush.hasDetailSides {
                let info = shaders[shader]
                shader = shaders.variant(
                    of: shader, surfaceFlags: info.surfaceFlags, contents: info.contents | MapLoader.Contents.detail)
            }
            bsp.brushSides.append(BSPBrushSide(plane: side.plane, shader: emitShader(shader)))
        }
        bsp.brushes.append(
            BSPBrush(firstSide: firstSide, sideCount: bsp.brushSides.count - firstSide, shader: brushShader))
    }

    /// Writes the surfaces, the tree and the model's counts (`AllocateLightmaps`, `FilterDrawsurfsIntoTree` and
    /// `EndModel`).
    ///
    /// - Parameters:
    ///   - model: The model record from ``beginModel(entity:)``.
    ///   - entity: The entity's number.
    ///   - surfaces: The entity's surfaces.
    ///   - tree: The entity's tree.
    mutating func endModel(_ model: BSPModel, entity: Int, surfaces: [DrawSurface], tree: inout BSPTree) {
        var finished = surfaces
        tree.brushOrigins = model.firstBrush
        allocateLightmaps(&finished)
        markDetailFaces(&finished, entity: entity)
        emitSurfaces(finished, tree: &tree)
        var record = model
        _ = emitNode(tree.head, tree: tree)
        record.surfaceCount = bsp.surfaces.count - model.firstSurface
        record.brushCount = bsp.brushes.count - model.firstBrush
        bsp.models.append(record)
    }

    /// Gives the faces of a `detail` entity's brushes the detail contents their brush sides' records have.
    ///
    /// Ritual's compiler writes such a face with the same record as its side: in `homes2evil.bsp` surfaces 135
    /// to 165 (`ottotrim11`, `lt_fluorescent1`, `ottocrate3`) have the records with `CONTENTS_DETAIL`. Lightmaps
    /// are grouped by shader before, as without the change.
    ///
    /// - Parameters:
    ///   - surfaces: The entity's surfaces.
    ///   - entity: The entity's number.
    private mutating func markDetailFaces(_ surfaces: inout [DrawSurface], entity: Int) {
        for index in surfaces.indices {
            guard let side = surfaces[index].side, entities[entity].brushes[side.brush].hasDetailSides else {
                continue
            }
            let info = shaders[surfaces[index].shader]
            surfaces[index].shader = shaders.variant(
                of: surfaces[index].shader, surfaceFlags: info.surfaceFlags,
                contents: info.contents | MapLoader.Contents.detail)
        }
    }

    /// Writes a node and everything under it, front first (`EmitDrawNode_r`).
    ///
    /// - Parameters:
    ///   - node: The node's number.
    ///   - tree: The tree.
    /// - Returns: The node's output number, or the leaf's as `-1 - number`.
    @discardableResult
    private mutating func emitNode(_ node: Int, tree: BSPTree) -> Int32 {
        let current = tree.nodes[node]
        guard current.plane != GeometryConstants.leafPlane else {
            emitLeaf(current, origin: tree.brushOrigins)
            return Int32(-bsp.leafs.count)
        }
        let number = bsp.nodes.count
        bsp.nodes.append(
            BSPNode(
                plane: current.plane, children: .zero, mins: SIMD3<Int32>(current.bounds.mins.rounded(.towardZero)),
                maxs: SIMD3<Int32>(current.bounds.maxs.rounded(.towardZero))))
        for index in 0..<2 {
            let child = current.children[index]
            if tree.nodes[child].plane == GeometryConstants.leafPlane {
                bsp.nodes[number].children[index] = Int32(-(bsp.leafs.count + 1))
                emitLeaf(tree.nodes[child], origin: tree.brushOrigins)
            } else {
                bsp.nodes[number].children[index] = Int32(bsp.nodes.count)
                emitNode(child, tree: tree)
            }
        }
        return Int32(number)
    }

    /// Writes a leaf with its brushes and, when open, its surfaces (`EmitLeaf`).
    ///
    /// - Parameters:
    ///   - node: The leaf.
    ///   - origin: The output number of the entity's first brush.
    private mutating func emitLeaf(_ node: TreeNode, origin: Int) {
        let firstBrush = bsp.leafBrushes.count
        bsp.leafBrushes += node.brushes.reversed().map { origin + $0 }
        let firstSurface = node.isOpaque ? 0 : bsp.leafSurfaces.count
        if !node.isOpaque { bsp.leafSurfaces += node.surfaceReferences.reversed() }
        bsp.leafs.append(
            BSPLeaf(
                cluster: node.cluster, area: node.area, mins: SIMD3<Int32>(node.bounds.mins.rounded(.towardZero)),
                maxs: SIMD3<Int32>(node.bounds.maxs.rounded(.towardZero)), firstLeafSurface: firstSurface,
                leafSurfaceCount: node.isOpaque ? 0 : bsp.leafSurfaces.count - firstSurface, firstLeafBrush: firstBrush,
                leafBrushCount: bsp.leafBrushes.count - firstBrush))
    }
}
