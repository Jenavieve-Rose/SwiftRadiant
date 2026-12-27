// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: VisMain, CalcVis, SortPortals (ties in the Visual C++ 6 qsort's order), CalcPortalVis,
// CalcPassagePortalVis, CalcPassageVis and CalcFastVis, id's q3map/vis.c
import Foundation
public import RadiantFoundation
public import RadiantMap

/// The map compiler's visibility stage: from the portals between clusters to the clusters each can see (q3map's
/// `vis`).
///
/// ```swift
/// let portals = try PortalFile(bytes: prt, file: "swamp1.prt")
/// let visibility = try await VisibilityCompiler.compile(portals)
/// bsp.visibility = visibility.lumpBytes
/// ```
public enum VisibilityCompiler {
    /// How the stage runs: the switches of `VisMain`.
    public struct Options: Sendable {
        /// How far the stage works out what each portal sees.
        public enum Flow: Sendable {
            /// Passages first, then the full flow clipped by them: q3map's default.
            case passagePortal
            /// The full flow without passages (`-nopassage`).
            case portal
            /// Passages only (`-passageOnly`), quicker and looser.
            case passage
            /// Only the first rough bound (`-fast`).
            case fast
        }

        /// How far the stage works out what each portal sees.
        public var flow: Flow

        /// Whether portals are flowed from the one that might see least (q3map's default; `-nosort` turns it off).
        ///
        /// The order is the one Ritual's compilers leave: `PComp` compares only the counts, so portals that might see
        /// as many are left as the Visual C++ 6 runtime's `qsort` leaves them (``CRTQuickSort``).
        public var sortsPortals: Bool

        /// How far behind a portal's flow the results it reads may lag, in sorted portals.
        ///
        /// A portal's flow reads the final rows of the portals already done, which q3map's threads leave to
        /// chance. Here the portal at sorted position `k` reads the results of positions before
        /// `k - window + 1` and the rough bound of the rest, so the output depends on the window but never on
        /// ``concurrency`` or timing. A window of 1 is Ritual's compilers run on one thread, portal order included; a
        /// wider one lets more portals run at once, as their threads did. The default is 32, as
        /// ``MapCompileOptions/visWindow`` explains.
        public var window: Int

        /// The most portals worked on at once; 1 runs everything on the caller.
        public var concurrency: Int

        /// How far the far plane is (`farplane`), or `nil` for none.
        ///
        /// Ritual's compilers take it from the worldspawn's `farplane` key or `-farplane`: no portal sees a
        /// portal whose sphere lies wholly beyond it, so nothing past it is ever visible. id's q3map has the
        /// test only as a comment.
        public var farplane: Float?

        /// Whether the full flows keep the separators they find for the next portal of the same cluster
        /// (`SEPERATORCACHE`, on in id's q3map and in Ritual's newq3map).
        ///
        /// The cache is filled while a target is clipped, and the search stops as soon as the target is gone, so
        /// a later portal of the cluster can be clipped by only some of the separators and stay visible when it
        /// shouldn't. Ritual's older q3map.exe flows without it: ``Flow/portal`` with this off gives its output.
        public var cachesSeparators = true

        /// The number of portals, in sorted order, given the full flow.
        ///
        /// The rest keep their rough bound, as in fast vis; `nil` flows them all. For tests that compare part of
        /// a slow map with a reference.
        var flowLimit: Int?

        /// Creates options.
        ///
        /// - Parameters:
        ///   - flow: The flow; q3map's default is ``Flow/passagePortal``.
        ///   - sortsPortals: Whether to sort the portals.
        ///   - window: How far behind a flow the results it reads may lag.
        ///   - concurrency: The most portals worked on at once; by default, one for each processor.
        ///   - farplane: How far the far plane is, or `nil` (or 0) for none.
        public init(
            flow: Flow = .passagePortal, sortsPortals: Bool = true, window: Int = 32,
            concurrency: Int = ProcessInfo.processInfo.activeProcessorCount, farplane: Float? = nil
        ) {
            self.farplane = farplane
            self.flow = flow
            self.sortsPortals = sortsPortals
            self.window = max(window, 1)
            self.concurrency = max(concurrency, 1)
        }
    }

    /// Works out which clusters can see which (`CalcVis`).
    ///
    /// `BasePortalVis` finds what each portal might see; the portals are sorted by that count; then the chosen
    /// flow finds what each sees, and `ClusterMerge` turns portal rows into cluster rows. Every step runs one
    /// task per portal or cluster and gathers the results by index.
    ///
    /// - Parameters:
    ///   - portalFile: The portals.
    ///   - options: How to run.
    ///   - file: The name errors carry.
    ///   - monitor: What follows the work and stops it.
    /// - Returns: The visibility rows.
    /// - Throws: ``MapCompileError`` when the portal file breaks a limit of q3map's, or when stopped.
    public static func compile(
        _ portalFile: PortalFile, options: Options = Options(), file: String = "portals",
        monitor: WorkMonitor = WorkMonitor()
    ) async throws(MapCompileError) -> ClusterVisibility {
        try MapCompileError.reading { () throws(MalformedDataError) in try portalFile.validate(file: file) }
        let graph = VisPortalGraph(file: portalFile)
        let concurrency = options.concurrency
        let farplane = options.farplane.flatMap { $0 > 0 ? $0 : nil }
        let floods = try await VisParallel.map(
            count: graph.portals.count, concurrency: concurrency,
            part: monitor.part(0...0.02, of: graph.portals.count)
        ) { graph.baseVisibility(of: $0, farplane: farplane) }
        let order =
            options.sortsPortals ? flowOrder(counts: floods.map(PortalBits.count)) : Array(graph.portals.indices)
        let portalVis: [[UInt64]]
        switch options.flow {
        case .fast: portalVis = floods
        case .portal, .passagePortal, .passage:
            portalVis = try await flow(
                graph: graph, floods: floods, order: order, options: options, file: file,
                monitor: monitor)
        }
        let rows = try await VisParallel.map(
            count: portalFile.clusterCount, concurrency: concurrency,
            part: monitor.part(0.98...1, of: portalFile.clusterCount)
        ) { graph.clusterRow($0, portalVis: portalVis) }
        return ClusterVisibility(clusterCount: portalFile.clusterCount, rows: rows.flatMap(\.self))
    }

    /// The order the portals are flowed in (`SortPortals`): from the one that might see least.
    ///
    /// `PComp` compares only the counts, so portals that might see as many stay as the Visual C++ 6 runtime's
    /// `qsort` leaves them, the order Ritual's compilers flowed them in.
    ///
    /// - Parameter counts: How many clusters each portal might see (`nummightsee`).
    /// - Returns: The portals' indices in flow order.
    static func flowOrder(counts: [Int]) -> [Int] {
        var order = Array(counts.indices)
        CRTQuickSort.sort(&order) { counts[$0] == counts[$1] ? 0 : counts[$0] < counts[$1] ? -1 : 1 }
        return order
    }

    /// Runs a full flow for every portal, in sorted order (`CalcPortalVis`, `CalcPassagePortalVis`,
    /// `CalcPassageVis`).
    ///
    /// - Parameters:
    ///   - graph: The portals.
    ///   - floods: Each portal's `portalflood` row.
    ///   - order: The portals in the order to flow them (`sorted_portals`).
    ///   - options: How to run.
    ///   - file: The name errors carry.
    ///   - monitor: What follows the work and stops it.
    /// - Returns: Each portal's `portalvis` row.
    /// - Throws: ``MapCompileError`` when a flow overflows a limit, or when stopped.
    private static func flow(
        graph: VisPortalGraph, floods: [[UInt64]], order: [Int], options: Options, file: String,
        monitor: WorkMonitor
    ) async throws(MapCompileError) -> [[UInt64]] {
        let kind: PortalFlow.Kind
        var passages: [[[UInt64]]] = []
        switch options.flow {
        case .portal, .fast: kind = .portal
        case .passagePortal: kind = .passagePortal
        case .passage: kind = .passage
        }
        if kind != .portal {
            passages = try await VisParallel.map(
                count: graph.portals.count, concurrency: options.concurrency,
                part: monitor.part(0.02...0.1, of: graph.portals.count)
            ) { graph.passages(of: $0, floods: floods) }
        }
        let flowed = min(options.flowLimit ?? order.count, order.count)
        var positions = [Int](repeating: Int.max, count: graph.portals.count)
        for (position, portal) in order.prefix(flowed).enumerated() { positions[portal] = position }
        let schedule = FlowSchedule(
            graph: graph, floods: floods, passages: passages, kind: kind, file: file, order: order,
            positions: positions, flowed: flowed, cachesSeparators: options.cachesSeparators)
        let cost = order.prefix(flowed).reduce(0) { $0 + FlowSchedule.cost(of: floods[$1]) }
        return try await schedule.run(
            window: options.window, concurrency: options.concurrency, part: monitor.part(0.1...0.98, of: cost))
    }
}
