// SPDX-License-Identifier: GPL-2.0-or-later

/// Gives out stretches of a buffer, and takes them back.
///
/// ```swift
/// var allocator = RangeAllocator()
/// let faces = allocator.allocate(24)  // 0..<24
/// allocator.free(faces)
/// ```
struct RangeAllocator: Sendable {
    /// The stretches between used ones, in order, with no two touching.
    private var gaps: [Range<Int>] = []

    /// The end of the last used stretch, up to which a draw has to go.
    private(set) var end = 0

    /// Returns a stretch that nobody else has.
    ///
    /// - Parameter count: The number of elements.
    /// - Returns: The stretch, in the first gap that is large enough or at the end.
    mutating func allocate(_ count: Int) -> Range<Int> {
        guard count > 0 else { return 0..<0 }
        if let index = gaps.firstIndex(where: { $0.count >= count }) {
            let start = gaps[index].lowerBound
            if gaps[index].count == count {
                gaps.remove(at: index)
            } else {
                gaps[index] = (start + count)..<gaps[index].upperBound
            }
            return start..<(start + count)
        }
        defer { end += count }
        return end..<(end + count)
    }

    /// Takes a stretch back.
    ///
    /// - Parameter range: The stretch, as ``allocate(_:)`` returned it.
    mutating func free(_ range: Range<Int>) {
        guard !range.isEmpty else { return }
        var freed = range
        let index = gaps.firstIndex { $0.lowerBound > range.lowerBound } ?? gaps.count
        var replaced = index..<index
        if index < gaps.count, gaps[index].lowerBound == freed.upperBound {
            freed = freed.lowerBound..<gaps[index].upperBound
            replaced = index..<(index + 1)
        }
        if index > 0, gaps[index - 1].upperBound == freed.lowerBound {
            freed = gaps[index - 1].lowerBound..<freed.upperBound
            replaced = (index - 1)..<replaced.upperBound
        }
        if freed.upperBound == end {
            gaps.removeSubrange(replaced)
            end = freed.lowerBound
        } else {
            gaps.replaceSubrange(replaced, with: CollectionOfOne(freed))
        }
    }
}

/// New content for parts of a buffer.
struct BufferPatches<Element: BitwiseCopyable & Sendable>: Sendable {
    /// A stretch of new elements.
    struct Patch: Sendable {
        /// The position of the first in the buffer.
        let start: Int

        /// The elements.
        var elements: [Element]
    }

    /// The stretches, a later one over an earlier.
    private(set) var patches: [Patch] = []

    /// The number of elements the buffer must hold.
    private(set) var end = 0

    /// Adds elements at a position.
    ///
    /// - Parameters:
    ///   - elements: The elements.
    ///   - start: The position of the first.
    mutating func write(_ elements: some Collection<Element>, at start: Int) {
        guard !elements.isEmpty else { return }
        end = max(end, start + elements.count)
        if let last = patches.indices.last, patches[last].start + patches[last].elements.count == start {
            patches[last].elements += elements
        } else {
            patches.append(Patch(start: start, elements: Array(elements)))
        }
    }

    /// Adds another set of patches over these.
    ///
    /// - Parameter other: The other patches.
    mutating func append(_ other: Self) {
        patches += other.patches
        end = max(end, other.end)
    }
}
