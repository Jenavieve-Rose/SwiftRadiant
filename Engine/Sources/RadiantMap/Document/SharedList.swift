// SPDX-License-Identifier: GPL-2.0-or-later

/// A list whose copies share everything they have in common, for keeping many versions of a map.
///
/// The elements lie in chunks. A changed copy holds new chunks only where elements changed, so an undo step on a
/// map of 15,000 brushes costs a few kilobytes and not the whole list.
///
/// ```swift
/// var next = list
/// next.edit { $0 == 5 ? .replace(6) : .keep }  // `list` is unchanged
/// ```
public struct SharedList<Element: Sendable>: RandomAccessCollection, Sendable {
    /// What a pass over the list does with an element.
    public enum Edit {
        /// The element stays.
        case keep

        /// Another element takes its place.
        case replace(Element)

        /// The element goes.
        case remove
    }

    /// The largest number of elements in a chunk.
    private static var chunkSize: Int { 128 }

    /// The elements in order.
    ///
    /// No chunk is empty.
    private var chunks: [[Element]] = []

    /// The position in the list of each chunk's first element.
    private var starts: [Int] = []

    /// The number of elements.
    public private(set) var count = 0

    /// Creates an empty list.
    public init() {}

    /// Creates a list of the elements of a sequence.
    ///
    /// - Parameter elements: The elements in order.
    public init(_ elements: some Sequence<Element>) {
        for element in elements { append(element) }
    }

    /// The position of the first element, which is 0.
    public var startIndex: Int { 0 }

    /// The position after the last element.
    public var endIndex: Int { count }

    /// The element at a position.
    ///
    /// - Complexity: O(log *n*), where *n* is the number of elements.
    /// - Parameter position: The position, from 0 to ``count`` − 1.
    public subscript(position: Int) -> Element {
        precondition((0..<count).contains(position), "position outside the list")
        var low = 0
        var high = starts.count
        while high - low > 1 {
            let middle = (low + high) / 2
            if starts[middle] <= position { low = middle } else { high = middle }
        }
        return chunks[low][position - starts[low]]
    }

    /// Returns whether two lists are the same without a look at the elements.
    ///
    /// - Parameter other: The other list.
    /// - Returns: `true` if every chunk is shared, as in a copy that wasn't changed. `false` says nothing about the
    ///   elements: they may still be equal.
    /// - Complexity: O(*c*) in the number of chunks.
    public func sharesStorage(with other: SharedList) -> Bool {
        chunks.count == other.chunks.count
            && zip(chunks, other.chunks).allSatisfy { $0.isTriviallyIdentical(to: $1) }
    }

    /// Returns an iterator over the elements in order.
    public func makeIterator() -> FlattenSequence<[[Element]]>.Iterator { chunks.joined().makeIterator() }

    /// Adds an element at the end.
    ///
    /// - Parameter element: The element.
    public mutating func append(_ element: Element) {
        if let last = chunks.indices.last, chunks[last].count < Self.chunkSize {
            chunks[last].append(element)
        } else {
            chunks.append([element])
            starts.append(count)
        }
        count += 1
    }

    /// Goes over every element once and changes those it is told to.
    ///
    /// - Complexity: O(*n*), where *n* is the number of elements.
    /// - Parameter decide: Returns what to do with an element.
    /// - Returns: `true` if anything changed; otherwise, `false`, and the list still shares all its storage.
    /// - Throws: What `decide` throws. The list is then as it was.
    @discardableResult
    public mutating func edit<Failure: Error>(
        _ decide: (Element) throws(Failure) -> Edit
    ) throws(Failure) -> Bool {
        var changed: [(index: Int, chunk: [Element])] = []
        for index in chunks.indices {
            if let chunk = try Self.edited(chunks[index], decide) { changed.append((index, chunk)) }
        }
        guard !changed.isEmpty else { return false }
        for (index, chunk) in changed { chunks[index] = chunk }
        chunks.removeAll(where: \.isEmpty)
        starts.removeAll(keepingCapacity: true)
        count = 0
        for chunk in chunks {
            starts.append(count)
            count += chunk.count
        }
        return true
    }

    /// Returns a chunk after a pass over it, or `nil` when nothing in it changed.
    ///
    /// - Parameters:
    ///   - chunk: The chunk.
    ///   - decide: Returns what to do with an element.
    /// - Returns: The new chunk, which may be empty.
    /// - Throws: What `decide` throws.
    private static func edited<Failure: Error>(
        _ chunk: [Element], _ decide: (Element) throws(Failure) -> Edit
    ) throws(Failure) -> [Element]? {
        var result: [Element]?
        for (position, element) in chunk.enumerated() {
            switch try decide(element) {
            case .keep: result?.append(element)
            case .replace(let other):
                if result == nil { result = Array(chunk[..<position]) }
                result?.append(other)
            case .remove:
                if result == nil { result = Array(chunk[..<position]) }
            }
        }
        return result
    }
}
