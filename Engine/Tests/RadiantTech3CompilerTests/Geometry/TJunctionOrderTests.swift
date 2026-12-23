// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: EdgeCompare, AddEdge and FixTJunctions, id's q3map/tjunction.c, sorted by the Visual C++ 6 qsort

import Testing

@testable import RadiantTech3Compiler

@Suite("The order and kind of t-junction edges, as Ritual's compiler had them")
struct TJunctionOrderTests {
    @Test("The runtime's sort orders a sound comparison fully")
    func soundComparison() {
        var items = [17, 3, 9, 3, 25, 0, -4, 11, 8, 8, 30, 2, 19, 5, 1, 14, 6, 22, 7, 12]
        CRTQuickSort.sort(&items) { $0 < $1 ? -1 : ($0 > $1 ? 1 : 0) }
        #expect(items == items.sorted())
    }

    /// `EdgeCompare` never answers "greater"; the runtime's selection sort then swaps the first element to the
    /// end of a shrinking part, which turns `a b c` into `b c a`, not the stable `a b c`.
    @Test("q3map's comparison that never says greater leaves a short array in the runtime's order")
    func brokenComparison() {
        var items = ["a", "b", "c"]
        CRTQuickSort.sort(&items) { _, _ in 0 }
        #expect(items == ["b", "c", "a"])
        var lengths: [Float] = [1, 3, 2]
        CRTQuickSort.sort(&lengths) { $0 < $1 ? -1 : 0 }
        #expect(lengths == [3, 2, 1])
    }

    /// A direction of (2/3, 2/3, -1/3) sums to exactly 1 in `float` but not in `double`; Ritual's x87 build
    /// sums in `double`, so the edge waits with the other non-axial ones.
    @Test("An edge whose direction sums to one only in float is not axial")
    func axialTest() {
        var fixer = TJunctionFixer()
        let edge = fixer.add(SIMD3(-2336, -3648, 144), SIMD3(-2304, -3616, 128), nonAxial: false)
        #expect(edge == TJunctionFixer.deferredEdge)
        #expect(fixer.add(SIMD3(0, 0, 0), SIMD3(0, 0, 64), nonAxial: false) == 0)
    }
}
