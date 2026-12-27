// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: RunThreadsOnIndividual, id's common/threads.c
import RadiantFoundation
import RadiantMap

/// The vis stage's way of doing independent work items at once (`RunThreadsOnIndividual`).
///
/// q3map hands item numbers to threads that write into shared portals. Here each item is a child task that
/// returns its own result, and the caller gathers the results by item number, so nothing is shared while the
/// tasks run and the output is the same for any number of tasks, or none.
enum VisParallel {
    /// Returns the results of a piece of work done for each item number, in item order.
    ///
    /// - Parameters:
    ///   - count: The number of items.
    ///   - concurrency: The most items worked on at once; 1 works them one after another on the caller.
    ///   - part: Counts the finished items, and says when to stop.
    ///   - work: The work for one item, which must depend on nothing but its item number and immutable input.
    /// - Returns: The results, the first item's first.
    /// - Throws: ``MapCompileError/stopped``.
    static func map<Output: Sendable>(
        count: Int, concurrency: Int, part: WorkPart, _ work: @escaping @Sendable (Int) -> Output
    ) async throws(MapCompileError) -> [Output] {
        let monitor = part.monitor
        /// Does one item, unless the work should stop.
        @Sendable func step(_ item: Int) -> Output? {
            guard !monitor.isStopped else { return nil }
            defer { part.advance() }
            return work(item)
        }
        guard concurrency > 1, count > 1 else {
            let outputs = (0..<count).compactMap(step)
            try MapCompileError.check(monitor)
            return outputs
        }
        let outputs = await withTaskGroup(of: (Int, Output?).self) { group in
            var slots = [Output?](repeating: nil, count: count)
            var next = 0
            while next < min(concurrency, count) {
                let item = next
                group.addTask { (item, step(item)) }
                next += 1
            }
            while let (item, output) = await group.next() {
                slots[item] = output
                if next < count, !monitor.isStopped {
                    let item = next
                    group.addTask { (item, step(item)) }
                    next += 1
                }
            }
            return slots.compactMap(\.self)
        }
        try MapCompileError.check(monitor)
        return outputs
    }
}
