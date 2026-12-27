// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: pstack_t, threaddata_t, PortalFlow, PassagePortalFlow, PassageFlow, RecursiveLeafFlow,
// RecursivePassagePortalFlow and RecursivePassageFlow, id's q3map/vis.h and q3map/visflow.c
import RadiantFoundation

/// What one portal's flow reads, all of it fixed while the flow runs.
struct PortalFlowInput: Sendable {
    /// The portals and clusters.
    let graph: VisPortalGraph

    /// Each portal's `portalflood` row.
    let floods: [[UInt64]]

    /// For each portal, its final `portalvis` row when its flow is done, else its `portalflood` row.
    let tests: [[UInt64]]

    /// Each portal's position in the sorted order; `Int.max` for a portal that isn't flowed.
    let positions: [Int]

    /// The sorted positions whose rows in ``tests`` this flow may read: those before it.
    let cutoff: Int

    /// The row a flow narrows by for a portal: what q3map reads as
    /// `p->status == stat_done ? p->portalvis : p->portalflood`.
    ///
    /// Only portals before ``cutoff`` count as done, whatever else has finished meanwhile, so the result
    /// doesn't depend on timing.
    ///
    /// - Parameter portal: The portal.
    /// - Returns: Its final row when it counts as done, else its rough bound.
    func test(_ portal: Int) -> [UInt64] {
        positions[portal] < cutoff ? tests[portal] : floods[portal]
    }

    /// Each portal's passages (`passages`), one `cansee` row for each portal of the cluster it leads into; empty
    /// for the flow without passages.
    let passages: [[[UInt64]]]

    /// The kind of flow.
    let kind: PortalFlow.Kind

    /// Whether the full flows cache separators (`SEPERATORCACHE`).
    let cachesSeparators: Bool

    /// The name errors carry.
    let file: String
}

/// One portal's flow through the clusters beyond it, which finds the portals it can see (`threaddata_t` and the
/// recursive flows of `visflow.c`).
///
/// q3map recurses with a `pstack_t` on the C stack for each portal crossed. This walks the same frames in the
/// same order on an explicit stack: frame `k` keeps the state q3map keeps in the `pstack_t` at depth `k` (its
/// `mightsee` row, the source and pass windings computed for the portal being crossed, and the separator cache),
/// in rows of flat arrays, so a deep flow needs no deep task stack.
struct PortalFlow {
    /// The three flows of `CalcVis`.
    enum Kind: Sendable {
        /// `RecursiveLeafFlow`, q3map's `-nopassage`.
        case portal
        /// `RecursivePassagePortalFlow`, q3map's default.
        case passagePortal
        /// `RecursivePassageFlow`, q3map's `-passageOnly`.
        case passage
    }

    /// A call of a recursive flow: a cluster whose portals are being tried.
    struct Frame {
        /// The cluster (`leaf`).
        let cluster: Int
        /// The portal the flow came in through (`portal` in the passage flows), whose passages apply.
        let through: Int
        /// The position in the cluster's portal list of the next portal to try (`i`).
        var next = 0
    }

    /// The fixed input.
    let input: PortalFlowInput

    /// The portal whose visibility is found (`thread->base`).
    let base: Int

    /// The words in a portal row.
    let words: Int

    /// The portals seen so far (`base->portalvis`).
    var vis: [UInt64]

    /// The `mightsee` row of each depth, ``words`` words apiece; depth 0 is the head.
    var might: [UInt64]

    /// The source winding of each depth (`stack.source`).
    var sources: [VisWinding]

    /// The pass winding of each depth (`stack.pass`); `nil` at the head.
    var passes: [VisWinding?]

    /// The separator cache of each depth, two runs of ``maximumSeparators`` (`seperators[2][MAX_SEPERATORS]`).
    var separators: [VisPlane]

    /// The separators in each run of each depth (`numseperators[2]`).
    var separatorCounts: [Int]

    /// The calls under way, the outermost first.
    var frames: [Frame] = []

    /// The most separators a cache holds (`MAX_SEPERATORS`).
    static let maximumSeparators = 64

    /// Sets up the head of a portal's flow (`PortalFlow`, `PassagePortalFlow`, `PassageFlow`).
    ///
    /// - Parameters:
    ///   - input: The fixed input.
    ///   - base: The portal.
    init(input: PortalFlowInput, base: Int) {
        self.input = input
        self.base = base
        words = input.graph.words
        vis = [UInt64](repeating: 0, count: words)
        might = input.floods[base]
        sources = [input.graph.portals[base].winding]
        passes = [nil]
        separators = []
        separatorCounts = []
    }

    /// Runs the flow and returns the portals the base portal can see (`portalvis`).
    ///
    /// - Parameter monitor: Says when to stop; the row is then unfinished.
    /// - Returns: The row.
    /// - Throws: ``MalformedDataError`` when a separator cache overflows (`MAX_SEPERATORS`).
    mutating func run(monitor: WorkMonitor) throws(MalformedDataError) -> [UInt64] {
        var steps = 0
        enter(cluster: input.graph.portals[base].leaf, through: base)
        while let depth = frames.indices.last {
            // One flow can take seconds.
            steps &+= 1
            if steps & 0xFF == 0, monitor.isStopped { return vis }
            let cluster = frames[depth].cluster
            let position = frames[depth].next
            let list = input.graph.clusterPortals[cluster]
            guard position < list.count else {
                frames.removeLast()
                continue
            }
            frames[depth].next += 1
            // The frame at index `depth` is q3map's stack at depth `depth + 1`.
            let level = depth + 1
            let entered: Bool
            switch input.kind {
            case .passage: entered = passageStep(level: level, frame: frames[depth], position: position)
            case .portal, .passagePortal:
                entered = try portalStep(level: level, frame: frames[depth], position: position)
            }
            if entered {
                let portal = list[position]
                enter(cluster: input.graph.portals[portal].leaf, through: portal)
            }
        }
        return vis
    }

    /// Starts a call of the recursive flow one level deeper, giving it a clean separator cache.
    ///
    /// - Parameters:
    ///   - cluster: The cluster to walk.
    ///   - through: The portal that led there.
    private mutating func enter(cluster: Int, through: Int) {
        frames.append(Frame(cluster: cluster, through: through))
        let level = frames.count
        while might.count < (level + 1) * words {
            might.append(contentsOf: repeatElement(0, count: words))
        }
        while sources.count <= level {
            sources.append(VisWinding())
            passes.append(nil)
        }
        while separatorCounts.count < (level + 1) * 2 {
            separatorCounts.append(0)
            separators.append(
                contentsOf: repeatElement(VisPlane(normal: .zero, dist: 0), count: Self.maximumSeparators))
        }
        separatorCounts[level * 2] = 0
        separatorCounts[level * 2 + 1] = 0
    }

    /// Fills the `mightsee` row of a level from the previous level's, the passage and the portal's test row, and
    /// says whether it holds a portal not yet seen.
    ///
    /// - Parameters:
    ///   - level: The level being filled.
    ///   - frame: The call the portal belongs to.
    ///   - position: The portal's position in the call's cluster, which picks the passage.
    ///   - portal: The portal.
    /// - Returns: `more`: whether a portal might be seen through it that isn't in ``vis``.
    mutating func narrowMight(level: Int, frame: Frame, position: Int, portal: Int) -> Bool {
        let test = input.test(portal)
        let previous = (level - 1) * words
        let current = level * words
        var more: UInt64 = 0
        if input.kind == .portal {
            for word in 0..<words {
                let bits = might[previous + word] & test[word]
                might[current + word] = bits
                more |= bits & ~vis[word]
            }
        } else {
            let cansee = input.passages[frame.through][position]
            for word in 0..<words {
                let bits = might[previous + word] & cansee[word] & test[word]
                might[current + word] = bits
                more |= bits & ~vis[word]
            }
        }
        return more != 0
    }

    /// Tries one portal of a call of `RecursivePassageFlow`.
    ///
    /// - Parameters:
    ///   - level: The level of the call.
    ///   - frame: The call.
    ///   - position: The portal's position in the call's cluster.
    /// - Returns: `true` if the flow goes on through the portal; otherwise, `false`.
    private mutating func passageStep(level: Int, frame: Frame, position: Int) -> Bool {
        let portal = input.graph.clusterPortals[frame.cluster][position]
        if !PortalBits.test(might, portal, offset: (level - 1) * words) { return false }  // can't possibly see it
        PortalBits.set(&vis, portal)  // mark the portal as visible
        return narrowMight(level: level, frame: frame, position: position, portal: portal)
    }
}
