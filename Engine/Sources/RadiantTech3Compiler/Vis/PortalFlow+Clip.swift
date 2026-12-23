// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: RecursiveLeafFlow (with and without SEPERATORCACHE), RecursivePassagePortalFlow and ClipToSeperators,
// id's q3map/visflow.c
import RadiantFoundation

extension PortalFlow {
    /// Tries one portal of a call of `RecursiveLeafFlow` or `RecursivePassagePortalFlow`: clips it to what the
    /// source can see through the previous pass portal, and records it as seen when something is left.
    ///
    /// On success the clipped source and pass windings are left in the level's slots for the next call to read.
    ///
    /// - Parameters:
    ///   - level: The level of the call.
    ///   - frame: The call.
    ///   - position: The portal's position in the call's cluster.
    /// - Returns: `true` if the flow goes on through the portal; otherwise, `false`.
    /// - Throws: ``MalformedDataError`` when a separator cache overflows.
    mutating func portalStep(level: Int, frame: Frame, position: Int) throws(MalformedDataError) -> Bool {
        let graph = input.graph
        let portal = graph.clusterPortals[frame.cluster][position]
        if !PortalBits.test(might, portal, offset: (level - 1) * words) { return false }  // can't possibly see it
        // if the portal can't see anything we haven't allready seen, skip it
        let more = narrowMight(level: level, frame: frame, position: position, portal: portal)
        if !more && PortalBits.test(vis, portal) { return false }
        let targetOrigin = graph.portals[portal].origin
        let targetRadius = graph.portals[portal].radius
        guard var pass = passInFrontOfBase(portal) else { return false }
        guard let source = sourceBehind(portal, level: level) else { return false }
        if passes[level - 1] != nil {
            guard
                let clipped = try clipBySeparators(
                    level: level, source: source, pass: pass, origin: targetOrigin, radius: targetRadius)
            else { return false }
            pass = clipped
        }
        // mark the portal as visible
        PortalBits.set(&vis, portal)
        sources[level] = source
        passes[level] = pass
        return true
    }

    /// The candidate portal's winding in front of the base portal's plane (`stack.pass`).
    ///
    /// - Parameter portal: The candidate portal.
    /// - Returns: The winding, or `nil` when nothing of it is in front.
    private func passInFrontOfBase(_ portal: Int) -> VisWinding? {
        let graph = input.graph
        let basePlane = graph.portals[base].plane
        let d1 = basePlane.distance(to: graph.portals[portal].origin)
        let targetRadius = graph.portals[portal].radius
        if d1 < -targetRadius {
            return nil
        } else if d1 > targetRadius {
            return graph.portals[portal].winding
        }
        return graph.portals[portal].winding.chopped(by: basePlane)
    }

    /// The previous level's source winding behind the candidate portal's plane (`stack.source`).
    ///
    /// - Parameters:
    ///   - portal: The candidate portal.
    ///   - level: The level of the call.
    /// - Returns: The winding, or `nil` when nothing of it is behind.
    private func sourceBehind(_ portal: Int, level: Int) -> VisWinding? {
        let graph = input.graph
        let targetPlane = graph.portals[portal].plane
        let baseRadius = graph.portals[base].radius
        let d2 = targetPlane.distance(to: graph.portals[base].origin)
        if d2 > baseRadius {  // MrE: vis-bug fix
            return nil
        } else if d2 < -baseRadius {
            return sources[level - 1]
        }
        return sources[level - 1].chopped(by: targetPlane.flipped)
    }

    /// Clips the pass winding by both runs of separators, from the cache when it has some (`SEPERATORCACHE`).
    ///
    /// With the cache, the separators come from the previous level's source and pass, the same for every portal
    /// of the cluster. Without it, as in Ritual's q3map.exe, they are found afresh for each portal from the
    /// source already chopped for it.
    ///
    /// - Parameters:
    ///   - level: The level of the call; the cache is its own.
    ///   - source: The source winding chopped for this portal (`stack.source`).
    ///   - pass: The candidate portal's winding.
    ///   - origin: The centre of the candidate portal's sphere, for the quick test.
    ///   - radius: The sphere's radius.
    /// - Returns: What is left, or `nil` when nothing is.
    /// - Throws: ``MalformedDataError`` when a cache overflows.
    private mutating func clipBySeparators(
        level: Int, source: VisWinding, pass: VisWinding, origin: SIMD3<Float>, radius: Float
    ) throws(MalformedDataError) -> VisWinding? {
        guard let previousPass = passes[level - 1] else { return pass }
        let caches = input.cachesSeparators
        let previousSource = caches ? sources[level - 1] : source
        var pass = pass
        for flip in [false, true] {
            let run = level * 2 + (flip ? 1 : 0)
            let cached = caches ? separatorCounts[run] : 0
            if cached > 0 {
                for index in 0..<cached {
                    guard let chopped = pass.chopped(by: separators[run * Self.maximumSeparators + index]) else {
                        return nil  // target is not visible
                    }
                    pass = chopped
                }
            } else {
                let clipped =
                    flip
                    ? try clipToSeparators(
                        source: previousPass, pass: previousSource, target: pass, flip: true, run: caches ? run : nil,
                        origin: origin, radius: radius)
                    : try clipToSeparators(
                        source: previousSource, pass: previousPass, target: pass, flip: false, run: caches ? run : nil,
                        origin: origin, radius: radius)
                guard let clipped else { return nil }
                pass = clipped
            }
        }
        return pass
    }

    /// Clips a target by the planes that separate a source from a pass winding, caching each plane it finds
    /// (`ClipToSeperators`).
    ///
    /// Each plane goes through an edge of the source and a point of the pass, with the source on one side and
    /// the pass on the other. The target keeps the pass's side, or the source's side when `flip` is set. As in
    /// q3map the search stops early when the target is clipped away, leaving the cache partial.
    ///
    /// - Parameters:
    ///   - source: The first winding.
    ///   - pass: The second winding.
    ///   - target: The winding to clip.
    ///   - flip: Whether to keep the source's side (`flipclip`).
    ///   - run: The cache run to add planes to, or `nil` to cache nothing.
    ///   - origin: The centre of the target portal's sphere, for the quick test (`stack->portal`).
    ///   - radius: The sphere's radius.
    /// - Returns: What is left of the target, or `nil` when nothing is.
    /// - Throws: ``MalformedDataError`` when the cache overflows (`MAX_SEPERATORS`).
    private mutating func clipToSeparators(
        source: VisWinding, pass: VisWinding, target: VisWinding, flip: Bool, run: Int?, origin: SIMD3<Float>,
        radius: Float
    ) throws(MalformedDataError) -> VisWinding? {
        var target = target
        for i in 0..<source.count {
            for j in 0..<pass.count {
                guard var plane = VisSeparators.plane(source: source, edge: i, pass: pass, point: j) else { continue }
                // flip the normal if we want the back side
                if flip { plane = plane.flipped }
                if let run {
                    if separatorCounts[run] >= Self.maximumSeparators - 1 {
                        throw MalformedDataError(
                            file: input.file, section: "vis", offset: 0, reason: "MAX_SEPERATORS")
                    }
                    separators[run * Self.maximumSeparators + separatorCounts[run]] = plane
                    separatorCounts[run] += 1
                }
                // MrE: fast check first
                let d = plane.distance(to: origin)
                if d < -radius { return nil }  // completely at the back of the seperator plane
                if d > radius { break }  // completely on the front of the seperator plane
                guard let chopped = target.chopped(by: plane) else { return nil }  // target is not visible
                target = chopped
                break  // optimization by Antony Suter
            }
        }
        return target
    }
}
