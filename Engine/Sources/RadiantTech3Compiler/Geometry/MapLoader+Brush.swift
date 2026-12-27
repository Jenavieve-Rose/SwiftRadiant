// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseRawBrush, RemoveDuplicateBrushPlanes, SetBrushContents, ParseBrush, AddBackSides and
// FinishBrush, id's q3map/map.c
import RadiantMap

extension MapLoader {
    /// The content flags the loader tests.
    enum Contents {
        /// `CONTENTS_SOLID`.
        static let solid: UInt32 = 1 << 0
        /// `CONTENTS_LAVA`, `CONTENTS_SLIME` and `CONTENTS_WATER`.
        static let liquid: UInt32 = (1 << 3) | (1 << 4) | (1 << 5)
        /// `CONTENTS_FOG`.
        static let fog: UInt32 = 1 << 6
        /// `CONTENTS_AREAPORTAL`.
        static let areaPortal: UInt32 = 1 << 15
        /// Ritual's four clip contents, player, monster, camera and weapon.
        static let clips: UInt32 = (1 << 16) | (1 << 17) | (1 << 18) | (1 << 19)
        /// The clips that make a brush detail in Ritual's compiler: player, monster and weapon, not camera.
        static let detailClips: UInt32 = 1 << 16 | 1 << 17 | 1 << 19
        /// `CONTENTS_ORIGIN`.
        static let origin: UInt32 = 1 << 24
        /// `CONTENTS_DETAIL`.
        static let detail: UInt32 = 1 << 27
        /// `CONTENTS_STRUCTURAL`.
        static let structural: UInt32 = 1 << 28
        /// `CONTENTS_TRANSLUCENT`.
        static let translucent: UInt32 = 1 << 29
    }

    /// Adds a brush to an entity, or drops it as q3map would (`ParseBrush` and `FinishBrush`).
    ///
    /// - Parameters:
    ///   - source: The brush as parsed.
    ///   - entity: The entity's number.
    ///   - sourceIndex: The brush's place among the entity's primitives.
    mutating func loadBrush(_ source: MapBrush, entity: Int, sourceIndex: Int) {
        var brush = Brush()
        brush.entity = entity
        brush.sourceIndex = sourceIndex
        for side in source.sides { brush.sides.append(makeSide(side)) }
        /// Says why the brush isn't in the compiled map.
        func leaveOut(_ reason: String) {
            messages.append(CompileMessage(reason, entity: sourceEntity, primitive: sourceIndex))
        }
        guard Self.removeDuplicatePlanes(&brush.sides) else {
            return leaveOut("Two sides of a brush lie back to back on one plane. The brush is left out.")
        }
        setContents(&brush)
        if options.noDetail && brush.contents & Contents.detail != 0 { return }
        if options.noWater && brush.contents & Contents.liquid != 0 { return }
        guard brush.createWindings(planes: planes) else {
            return leaveOut("The sides of a brush don't enclose a space. The brush is left out.")
        }
        if brush.contents & Contents.origin != 0 {
            guard entity != 0 else {
                return leaveOut("An origin brush belongs to the world, where it does nothing.")
            }
            let center = (brush.bounds.mins + brush.bounds.maxs) * 0.5
            let whole = Self.originKey(brush.bounds)
            entities[entity].setValue("\(whole.x) \(whole.y) \(whole.z)", forKey: "origin")
            entities[entity].origin = center
            return
        }
        if brush.contents & Contents.areaPortal != 0 && entity != 0 {
            return leaveOut("An area portal belongs to an entity. Only the world can have area portals.")
        }
        addBevels(&brush)
        entities[entity].brushes.insert(brush, at: 0)
    }

    /// One side with its plane, shader and texture projection (the side loop of `ParseRawBrush`).
    ///
    /// Of the contents written after the texture only `CONTENTS_DETAIL` counts, as in q3map; Ritual's own
    /// settings for the face pick a variant of the shader.
    ///
    /// - Parameter source: The side as parsed.
    /// - Returns: The side.
    private mutating func makeSide(_ source: MapBrushSide) -> BrushSide {
        let points = source.points.map { Vec3(Float($0.x), Float($0.y), Float($0.z)) }
        let plane = points.count == 3 ? planes.find(points: points[0], points[1], points[2]) : -1
        var settings = source.settings
        let name = "textures/" + source.texture
        if let flags = source.flags, UInt32(bitPattern: flags.contents) & Contents.detail != 0 {
            let plain = shaders.index(for: name, settings: settings)
            let info = shaders[plain]
            if info.contents & Contents.detail == 0 { settings.append(.addParameter("detail")) }
        }
        var side = BrushSide(plane: plane, shader: shaders.index(for: name, settings: settings))
        if plane >= 0 { side.textureVectors = Self.textureVectors(plane: planes[plane], projection: source.projection) }
        return side
    }

    /// Drops degenerate and repeated sides; fails when two sides face each other on one plane
    /// (`RemoveDuplicateBrushPlanes`).
    ///
    /// - Parameter sides: The sides.
    /// - Returns: Whether the brush can enclose a volume.
    static func removeDuplicatePlanes(_ sides: inout [BrushSide]) -> Bool {
        var index = 1
        while index < sides.count {
            if sides[index].plane == -1 {
                sides.remove(at: index)
                continue
            }
            var removed = false
            for earlier in 0..<index {
                if sides[index].plane == sides[earlier].plane {
                    sides.remove(at: index)
                    removed = true
                    break
                }
                if sides[index].plane == (sides[earlier].plane ^ 1) { return false }
            }
            if !removed { index += 1 }
        }
        return true
    }

    /// Sets the brush's contents and whether it is detail and opaque (`SetBrushContents`).
    ///
    /// Ritual's compiler takes the contents of all the sides together, where id's takes the first side's: a
    /// face's `+surfaceparm` can give one side of a brush contents the others lack. It also makes a brush
    /// detail when its sides' contents differ, when it has no contents, or when it is a player, monster or
    /// weapon clip; this rule matches every brush record of `swamp1.bsp`. A brush both detail and structural
    /// loses structural, where id's loses detail: `homes2evil.bsp` brushes 715 (`skip`) and 1953
    /// (`wl_window1_inside`) are translucent detail, 27 brushes in all. The flags of the sides after the
    /// first are kept for the brush record.
    ///
    /// A liquid brush stays out of the structural tree as detail does, though its contents do not say detail:
    /// `swamp1.bsp`'s 287 `swampwater` brushes (slime and camera clip, not translucent) have no detail bit, yet
    /// built as structural they give 3916 nodes where Ritual's tree has 4148, and left out, the tree is
    /// Ritual's node for node. Only slime is seen; water and lava are taken to follow it.
    ///
    /// - Parameter brush: The brush.
    func setContents(_ brush: inout Brush) {
        guard let first = brush.sides.first else { return }
        var contents: UInt32 = 0
        var kinds = Set<UInt32>()
        for side in brush.sides {
            guard let shader = side.shader else { continue }
            contents |= shaders[shader].contents
            kinds.insert(shaders[shader].contents)
        }
        brush.contentShader = first.shader
        brush.surfaceFlags = brush.sides.dropFirst().reduce(0) { flags, side in
            side.shader.map { flags | shaders[$0].surfaceFlags } ?? flags
        }
        if contents & Contents.detail != 0 && contents & Contents.structural != 0 { contents &= ~Contents.structural }
        if options.fullDetail { contents &= ~Contents.detail }
        if contents & Contents.translucent != 0 && contents & Contents.structural == 0 {
            contents |= Contents.detail
        }
        if !options.fullDetail && contents & Contents.structural == 0
            && (kinds.count > 1 || contents == 0 || contents & Contents.detailClips != 0)
        {
            contents |= Contents.detail
        }
        brush.isDetail = contents & Contents.detail != 0 || contents & Contents.liquid != 0
        brush.isOpaque = contents & Contents.translucent == 0
        brush.contents = contents
    }
}
