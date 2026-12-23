// SPDX-License-Identifier: GPL-2.0-or-later
import Testing

@testable import RadiantMap

/// The list that holds a map's objects, whose versions share what they have in common.
@Suite("Shared list")
struct SharedListTests {
    /// Numbers over several chunks.
    private let list = SharedList(0..<1000)

    @Test("It reads as an array does")
    func collection() {
        #expect(list.count == 1000)
        #expect(Array(list) == Array(0..<1000))
        #expect([0, 127, 128, 999].map { list[$0] } == [0, 127, 128, 999])
        #expect(SharedList<Int>().isEmpty)
    }

    @Test("Appending keeps the order")
    func append() {
        var changed = list
        changed.append(1000)
        #expect(Array(changed) == Array(0...1000))
        #expect(list.count == 1000)
    }

    @Test("Elements are replaced and removed in one pass")
    func edit() {
        var changed = list
        let didChange = changed.edit { value in
            if value == 5 { return .replace(-5) }
            return value >= 128 && value < 900 ? .remove : .keep
        }
        #expect(didChange)
        #expect(Array(changed) == [0, 1, 2, 3, 4, -5] + Array(6..<128) + Array(900..<1000))
        #expect(changed[128] == 900)
    }

    @Test("A pass that changes nothing says so")
    func noEdit() {
        var changed = list
        let didChange = changed.edit { _ in .keep }
        #expect(!didChange)
    }
}
