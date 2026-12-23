// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Ritual's ordering of the entity light visibility lists, inferred from retail BSPs (no source)
import RadiantFoundation

extension LightStage {
    /// The size at or below which a range is sorted by repeatedly moving its largest entry to its end.
    static let shortSortSize = 8

    /// Sorts a leaf's lights nearest first, leaving lights at equal distances where Ritual's tool left them.
    ///
    /// The retail lists order equal distances neither by index nor stably. They fit an unstable quicksort
    /// of the lights in index order: the middle entry of a range is swapped to its start as the pivot,
    /// the rest split by scanning in from both ends (each scan passes over entries equal to the pivot), the
    /// pivot swapped to where the scan from the end stopped, and only the entries before that and from
    /// where the scan from the start stopped sorted further; ranges of ``shortSortSize`` or fewer are
    /// finished by moving the largest remaining entry (the first of equals) to the end. This reproduces
    /// the order of every list in Ritual's retail maps whose lights match, against 70 % of homes2evil's
    /// for a sort that breaks ties by index.
    ///
    /// - Parameter entries: The lights and their distances, in index order; sorted in place.
    static func sortByDistance(_ entries: inout [(distance: Float, light: Int)]) {
        if entries.count < 2 { return }
        var ranges = [(entries.startIndex, entries.endIndex - 1)]
        while let (low, high) = ranges.popLast() {
            if high - low + 1 <= shortSortSize {
                shortSort(&entries, low, high)
                continue
            }
            let (pivot, upper) = partition(&entries, low, high)
            if low < pivot - 1 { ranges.append((low, pivot - 1)) }
            if upper < high { ranges.append((upper, high)) }
        }
    }

    /// Splits a range around its middle entry.
    ///
    /// - Parameters:
    ///   - entries: The entries; the range is rearranged.
    ///   - low: The range's first index.
    ///   - high: The range's last index.
    /// - Returns: The pivot's final index, before which entries are no farther, and the first index of
    ///   the entries still to sort after it; entries between the two are as far as the pivot.
    private static func partition(
        _ entries: inout [(distance: Float, light: Int)], _ low: Int, _ high: Int
    ) -> (pivot: Int, upper: Int) {
        entries.swapAt(low + (high - low + 1) / 2, low)
        let pivot = entries[low].distance
        var up = low
        var down = high + 1
        while true {
            up += 1
            while up <= high && entries[up].distance <= pivot { up += 1 }
            down -= 1
            while down > low && entries[down].distance >= pivot { down -= 1 }
            if down < up { break }
            entries.swapAt(up, down)
        }
        entries.swapAt(low, down)
        return (down, up)
    }

    /// Sorts a short range by moving its largest entry to its end, again and again.
    ///
    /// - Parameters:
    ///   - entries: The entries; the range is sorted.
    ///   - low: The range's first index.
    ///   - high: The range's last index.
    private static func shortSort(_ entries: inout [(distance: Float, light: Int)], _ low: Int, _ high: Int) {
        var end = high
        while end > low {
            var largest = low
            for index in (low + 1)...end where entries[index].distance > entries[largest].distance {
                largest = index
            }
            entries.swapAt(largest, end)
            end -= 1
        }
    }
}
