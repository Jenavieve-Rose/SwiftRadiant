// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the quicksort of the Visual C++ 6 C runtime's qsort, which Ritual's compiler was built with

/// The order the Visual C++ 6 runtime's `qsort` leaves an array in.
///
/// q3map's `EdgeCompare` never answers "greater", so the order it gives depends on the sort itself, and Ritual's
/// files show the runtime's: a quicksort that takes the middle element as its pivot and hands parts of eight or
/// fewer to a selection sort that swaps the greatest it finds (here always the first) to the end. vis's `PComp`
/// compares only how many clusters each portal might see, so the order of the portals it flows depends on the
/// sort in the same way.
enum CRTQuickSort {
    /// Partitions of this many or fewer go to the selection sort (`CUTOFF`).
    static let cutoff = 8

    /// Sorts an array in place as the runtime's `qsort` does.
    ///
    /// - Parameters:
    ///   - items: The array.
    ///   - compare: The comparison, negative, zero or positive as C's.
    static func sort<Element>(_ items: inout [Element], by compare: (Element, Element) -> Int) {
        guard items.count >= 2 else { return }
        var stack: [(Int, Int)] = []
        var low = 0
        var high = items.count - 1
        while true {
            if high - low + 1 <= cutoff {
                shortSort(&items, low, high, compare)
            } else {
                let (upper, lower) = partition(&items, low, high, compare)
                if upper - 1 - low >= high - lower {
                    if low + 1 < upper { stack.append((low, upper - 1)) }
                    if lower < high {
                        low = lower
                        continue
                    }
                } else {
                    if lower < high { stack.append((lower, high)) }
                    if low + 1 < upper {
                        high = upper - 1
                        continue
                    }
                }
            }
            guard let next = stack.popLast() else { return }
            (low, high) = next
        }
    }

    /// Splits a part around its middle element, which ends where the scan from the top stopped.
    ///
    /// - Parameters:
    ///   - items: The array.
    ///   - low: The part's first index.
    ///   - high: The part's last index.
    ///   - compare: The comparison.
    /// - Returns: Where the pivot ended (`higuy`) and where the scan from the bottom stopped (`loguy`).
    private static func partition<Element>(
        _ items: inout [Element], _ low: Int, _ high: Int, _ compare: (Element, Element) -> Int
    ) -> (Int, Int) {
        let middle = low + (high - low + 1) / 2
        items.swapAt(middle, low)
        var lower = low
        var upper = high + 1
        while true {
            repeat { lower += 1 } while lower <= high && compare(items[lower], items[low]) <= 0
            repeat { upper -= 1 } while upper > low && compare(items[upper], items[low]) >= 0
            if upper < lower { break }
            items.swapAt(lower, upper)
        }
        items.swapAt(low, upper)
        return (upper, lower)
    }

    /// Sorts a short part by moving the greatest element to the end, again and again (`shortsort`).
    ///
    /// - Parameters:
    ///   - items: The array.
    ///   - low: The part's first index.
    ///   - high: The part's last index.
    ///   - compare: The comparison.
    private static func shortSort<Element>(
        _ items: inout [Element], _ low: Int, _ high: Int, _ compare: (Element, Element) -> Int
    ) {
        var high = high
        while high > low {
            var greatest = low
            for index in (low + 1)...high where compare(items[index], items[greatest]) > 0 {
                greatest = index
            }
            items.swapAt(greatest, high)
            high -= 1
        }
    }
}
