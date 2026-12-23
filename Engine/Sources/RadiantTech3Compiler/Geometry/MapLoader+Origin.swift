// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseMapEntity and AdjustBrushesForOrigin, id's q3map/map.c, with Ritual's centred brush models
import RadiantMap

extension MapLoader {
    /// Gives a brush model without an origin one at the middle of its brushes, as Ritual's compiler does.
    ///
    /// Every inline model of `swamp1.bsp` and `homes2evil.bsp` has an `origin` key, and their bounds sit around it.
    /// Where the source had none, the key is the centre of the brushes' bounds cut to whole units toward zero, as
    /// a C `(int)` cast does: the patches don't count (`swamp1` model 9), and a model of patches alone gets
    /// `0 0 0`, the centre of cleared bounds (`homes2evil` model 62). The brushes and patches are then moved so
    /// the origin is theirs, as for an origin brush.
    ///
    /// - Parameter entity: The entity, not the world nor a `func_group`, after its primitives are loaded.
    /// - Returns: The entity with its `origin` key and origin set, or unchanged when it had a key or no primitives.
    func centredOrigin(of entity: GeometryEntity) -> GeometryEntity {
        guard entity.brushes.count + entity.patches.count > 0,
            !entity.pairs.contains(where: { $0.key == "origin" })
        else { return entity }
        var bounds = Bounds()
        for brush in entity.brushes {
            bounds.add(brush.bounds.mins)
            bounds.add(brush.bounds.maxs)
        }
        let whole = Self.originKey(bounds)
        var result = entity
        result.setValue("\(whole.x) \(whole.y) \(whole.z)", forKey: "origin")
        result.origin = Vec3(Float(whole.x), Float(whole.y), Float(whole.z))
        return result
    }

    /// The whole-unit `origin` key at the centre of some bounds, as Ritual's compiler writes it.
    ///
    /// Each axis is `(int)((mins + maxs) * 0.5)`, cut toward zero, but the axes round differently: the x sum
    /// stays wide while y and z are stored as `float` first, as an x87 build that keeps one value in a register
    /// would. Over the 653 inline models of `swamp1`, `homes2evil`, `cemetery`, `cliff1`, `fakkhouse` and
    /// `oracle`, this misses no key; all axes wide misses 11 and all `float` 6. No map tells z's rule apart, so
    /// it takes y's.
    ///
    /// - Parameter bounds: The bounds.
    /// - Returns: The key's three numbers.
    static func originKey(_ bounds: Bounds) -> SIMD3<Int> {
        let x = (Double(bounds.mins.x) + Double(bounds.maxs.x)) * 0.5
        let rest = (bounds.mins + bounds.maxs) * 0.5
        return SIMD3(Int(x), Int(rest.y), Int(rest.z))
    }
}
