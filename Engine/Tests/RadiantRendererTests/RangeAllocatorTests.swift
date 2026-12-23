// SPDX-License-Identifier: GPL-2.0-or-later
import Testing

@testable import RadiantRenderer

@Suite("Buffer space")
struct RangeAllocatorTests {
    @Test("A freed stretch is used again")
    func reuse() {
        var space = RangeAllocator()
        let first = space.allocate(10)
        let second = space.allocate(5)
        #expect(first == 0..<10)
        #expect(second == 10..<15)
        space.free(first)
        #expect(space.allocate(4) == 0..<4)
        #expect(space.allocate(6) == 4..<10)
        #expect(space.end == 15)
    }

    @Test("Free neighbours become one, and the end moves back")
    func joining() {
        var space = RangeAllocator()
        let parts = (0..<4).map { _ in space.allocate(8) }
        space.free(parts[0])
        space.free(parts[2])
        space.free(parts[1])
        #expect(space.allocate(24) == 0..<24)
        space.free(0..<24)
        space.free(parts[3])
        #expect(space.end == 0)
    }

    @Test("Stretches in use never overlap, whatever the order")
    func random() {
        var space = RangeAllocator()
        var used: [Range<Int>] = []
        var state: UInt64 = 7
        func next(_ limit: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int(state >> 33) % limit
        }
        for _ in 0..<5000 {
            if used.count > 40 || (!used.isEmpty && next(3) == 0) {
                space.free(used.remove(at: next(used.count)))
            } else {
                used.append(space.allocate(next(50) + 1))
            }
            let sorted = used.sorted { $0.lowerBound < $1.lowerBound }
            #expect(zip(sorted, sorted.dropFirst()).allSatisfy { $0.upperBound <= $1.lowerBound })
            #expect((sorted.last?.upperBound ?? 0) == space.end)
        }
    }
}
