// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: RunThreadsOnIndividual over PortalFlow, PassagePortalFlow and PassageFlow, id's common/threads.c and
// q3map/visflow.c
import RadiantFoundation
import RadiantMap

/// Runs the flows of the sorted portals on a sliding window, as many at once as allowed.
///
/// q3map's threads take the sorted portals in turn, and each flow reads the final rows of whichever portals
/// happen to be done. Here the flow at sorted position `k` reads the final rows of positions before
/// `k - window + 1` only, and the rough bound of the rest, so it starts once those are done and its result
/// depends on the window alone. Results come back by position into a value the flows never share while they
/// run; a flow starts with its own copy of the rows it may read.
struct FlowSchedule: Sendable {
    /// The portals and clusters.
    let graph: VisPortalGraph
    /// Each portal's `portalflood` row.
    let floods: [[UInt64]]
    /// Each portal's passages, or none for the flow without them.
    let passages: [[[UInt64]]]
    /// The kind of flow.
    let kind: PortalFlow.Kind
    /// The name errors carry.
    let file: String
    /// The portals in sorted order (`sorted_portals`).
    let order: [Int]
    /// Each portal's sorted position; `Int.max` for one not flowed.
    let positions: [Int]
    /// The number of sorted portals flowed.
    let flowed: Int
    /// Whether the full flows cache separators (`SEPERATORCACHE`).
    let cachesSeparators: Bool

    /// What a finished flow sends back: its position and its row or error.
    typealias Finished = (position: Int, result: Result<[UInt64], MalformedDataError>)

    /// Flows every portal and returns each one's `portalvis` row; portals not flowed keep their rough bound.
    ///
    /// - Parameters:
    ///   - window: How far behind a flow the results it reads may lag; at least 1.
    ///   - concurrency: The most flows at once.
    ///   - part: Counts the portals each finished flow might have seen, and says when to stop.
    /// - Returns: Each portal's row, by portal number.
    /// - Throws: ``MapCompileError`` from the first sorted portal whose flow overflows a limit, or when stopped.
    func run(window: Int, concurrency: Int, part: WorkPart) async throws(MapCompileError) -> [[UInt64]] {
        let monitor = part.monitor
        var tests = floods
        let failure: (position: Int, error: MalformedDataError)? = await withTaskGroup(of: Finished.self) {
            group in
            var done = [Bool](repeating: false, count: flowed)
            var published = 0
            var next = 0
            var running = 0
            var failure: (position: Int, error: MalformedDataError)?
            while true {
                while failure == nil, !monitor.isStopped, next < flowed, running < max(concurrency, 1),
                    published >= next - window + 1
                {
                    group.addTask { [self, tests, next] in
                        (
                            next,
                            flow(
                                position: next, tests: tests, cutoff: max(next - window + 1, 0), monitor: monitor)
                        )
                    }
                    next += 1
                    running += 1
                }
                guard let finished = await group.next() else { break }
                running -= 1
                switch finished.result {
                case .success(let row):
                    tests[order[finished.position]] = row
                    done[finished.position] = true
                    part.advance(by: Self.cost(of: floods[order[finished.position]]))
                    while published < next, done[published] { published += 1 }
                case .failure(let error):
                    if finished.position < failure?.position ?? Int.max { failure = (finished.position, error) }
                }
            }
            return failure
        }
        try MapCompileError.check(monitor)
        if let failure { throw .broken(failure.error, entity: nil) }
        return tests
    }

    /// About how long a portal's flow takes beside the others', which only the progress shown depends on.
    ///
    /// - Parameter flood: The portals it might see.
    /// - Returns: The cost, 1 or more.
    static func cost(of flood: [UInt64]) -> Int { PortalBits.count(flood) + 1 }

    /// Flows the portal at a sorted position.
    ///
    /// - Parameters:
    ///   - position: The sorted position.
    ///   - tests: The rows done so far, by portal.
    ///   - cutoff: The sorted positions whose rows the flow may read: those before it.
    ///   - monitor: Says when to stop; the row is then unfinished.
    /// - Returns: The portal's `portalvis` row, or the error its flow hit.
    func flow(
        position: Int, tests: [[UInt64]], cutoff: Int, monitor: WorkMonitor
    ) -> Result<[UInt64], MalformedDataError> {
        let input = PortalFlowInput(
            graph: graph, floods: floods, tests: tests, positions: positions, cutoff: cutoff, passages: passages,
            kind: kind, cachesSeparators: cachesSeparators, file: file)
        var flow = PortalFlow(input: input, base: order[position])
        return Result { () throws(MalformedDataError) in try flow.run(monitor: monitor) }
    }
}
