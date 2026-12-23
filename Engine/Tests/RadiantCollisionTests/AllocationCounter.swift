// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Synchronization

/// Counts the heap allocations one thread makes while it runs some work, for design audit A4.1.
///
/// The counter swaps the allocation functions of the process's default malloc zone for ones that count calls
/// made on the measuring thread and then forward to the originals, and puts the originals back when the work
/// is done. Other threads' allocations pass through uncounted. Under a sanitizer that replaces malloc the zone
/// is never called, so ``isAvailable`` is `false` and tests that use the counter are skipped.
///
/// ```swift
/// let allocations = AllocationCounter.count { _ = try? clip.trace(from: a, to: b, mask: .solid, context: &context) }
/// ```
enum AllocationCounter {
    /// `malloc`-shaped zone functions: the zone and a size.
    typealias SizeFunction = @convention(c) (UnsafeMutablePointer<malloc_zone_t>?, Int) -> UnsafeMutableRawPointer?
    /// `calloc`-shaped zone functions: the zone, a count and a size.
    typealias CountFunction =
        @convention(c) (UnsafeMutablePointer<malloc_zone_t>?, Int, Int) -> UnsafeMutableRawPointer?
    /// `realloc`-shaped zone functions: the zone, the old block and a size.
    typealias ResizeFunction =
        @convention(c) (UnsafeMutablePointer<malloc_zone_t>?, UnsafeMutableRawPointer?, Int) -> UnsafeMutableRawPointer?
    /// Typed `malloc`: the zone, a size and a type.
    typealias TypedSizeFunction =
        @convention(c) (UnsafeMutablePointer<malloc_zone_t>?, Int, malloc_type_id_t) -> UnsafeMutableRawPointer?
    /// Typed `calloc`: the zone, a count, a size and a type.
    typealias TypedCountFunction =
        @convention(c) (UnsafeMutablePointer<malloc_zone_t>?, Int, Int, malloc_type_id_t) -> UnsafeMutableRawPointer?

    /// The measuring thread, or 0 when nothing is measured.
    static let measuredThread = Atomic<UInt>(0)
    /// The allocations counted so far.
    static let counted = Atomic<Int>(0)
    /// The original `malloc`.
    static let originalMalloc = Atomic<UInt>(0)
    /// The original `calloc`.
    static let originalCalloc = Atomic<UInt>(0)
    /// The original `realloc`.
    static let originalRealloc = Atomic<UInt>(0)
    /// The original typed `malloc`.
    static let originalTypedMalloc = Atomic<UInt>(0)
    /// The original typed `calloc`.
    static let originalTypedCalloc = Atomic<UInt>(0)
    /// One measurement at a time.
    static let measuring = Mutex(())

    /// A Boolean value that indicates whether the counter sees allocations in this process: it counts a known
    /// allocation once to find out.
    static let isAvailable: Bool = count { _ = makeEscapingArray() } > 0

    /// Returns how many heap allocations the calling thread makes while running some work.
    ///
    /// - Parameter work: The work to measure.
    /// - Returns: The allocations counted, or 0 when the default zone can't be found or changed.
    static func count(_ work: () -> Void) -> Int {
        measuring.withLock { _ in
            guard let zone = unsafe defaultZone(), unsafe makeWritable(zone) else { return 0 }
            unsafe install(zone)
            counted.store(0, ordering: .relaxed)
            measuredThread.store(currentThread(), ordering: .relaxed)
            work()
            measuredThread.store(0, ordering: .relaxed)
            unsafe uninstall(zone)
            return counted.load(ordering: .relaxed)
        }
    }

    /// Returns an array that the optimiser can't keep on the stack.
    ///
    /// - Returns: A new array on the heap.
    @inline(never)
    static func makeEscapingArray() -> [Int] {
        [Int](repeating: 7, count: 64 + Int(counted.load(ordering: .relaxed) & 1))
    }

    /// Returns the calling thread's identity.
    ///
    /// - Returns: `pthread_self()` as a number.
    static func currentThread() -> UInt { unsafe UInt(bitPattern: pthread_self()) }

    /// Counts a call if it was made on the measuring thread.
    static func note() {
        if currentThread() == measuredThread.load(ordering: .relaxed) { counted.add(1, ordering: .relaxed) }
    }

    /// Returns the process's default malloc zone, the first the system lists (`malloc_default_zone()` returns
    /// a wrapper that `malloc` bypasses).
    ///
    /// - Returns: The zone, or `nil` when none is listed.
    static func defaultZone() -> UnsafeMutablePointer<malloc_zone_t>? {
        var addresses: UnsafeMutablePointer<vm_address_t>?
        var zoneCount: UInt32 = 0
        guard unsafe malloc_get_all_zones(mach_task_self_, nil, &addresses, &zoneCount) == KERN_SUCCESS,
            zoneCount > 0, let addresses = unsafe addresses
        else { return nil }
        return unsafe UnsafeMutablePointer<malloc_zone_t>(bitPattern: UInt(addresses[0]))
    }

    /// Makes the page holding a zone's function table writable.
    ///
    /// - Parameter zone: The zone.
    /// - Returns: `true` if the page can now be written.
    static func makeWritable(_ zone: UnsafeMutablePointer<malloc_zone_t>) -> Bool {
        let page = UInt(getpagesize())
        guard let start = unsafe UnsafeMutableRawPointer(bitPattern: UInt(bitPattern: zone) & ~(page - 1)) else {
            return false
        }
        return unsafe mprotect(start, Int(page), PROT_READ | PROT_WRITE) == 0
    }

    /// Swaps the zone's allocation functions for counting ones, keeping the originals.
    ///
    /// - Parameter zone: The zone.
    static func install(_ zone: UnsafeMutablePointer<malloc_zone_t>) {
        unsafe originalMalloc.store(unsafeBitCast(zone.pointee.malloc, to: UInt.self), ordering: .relaxed)
        unsafe originalCalloc.store(unsafeBitCast(zone.pointee.calloc, to: UInt.self), ordering: .relaxed)
        unsafe originalRealloc.store(unsafeBitCast(zone.pointee.realloc, to: UInt.self), ordering: .relaxed)
        unsafe originalTypedMalloc.store(
            unsafeBitCast(zone.pointee.malloc_type_malloc, to: UInt.self), ordering: .relaxed)
        unsafe originalTypedCalloc.store(
            unsafeBitCast(zone.pointee.malloc_type_calloc, to: UInt.self), ordering: .relaxed)
        unsafe zone.pointee.malloc = countingMalloc
        unsafe zone.pointee.calloc = countingCalloc
        unsafe zone.pointee.realloc = countingRealloc
        unsafe zone.pointee.malloc_type_malloc = countingTypedMalloc
        unsafe zone.pointee.malloc_type_calloc = countingTypedCalloc
    }

    /// Puts the zone's original allocation functions back.
    ///
    /// - Parameter zone: The zone.
    static func uninstall(_ zone: UnsafeMutablePointer<malloc_zone_t>) {
        unsafe zone.pointee.malloc = unsafeBitCast(originalMalloc.load(ordering: .relaxed), to: SizeFunction.self)
        unsafe zone.pointee.calloc = unsafeBitCast(originalCalloc.load(ordering: .relaxed), to: CountFunction.self)
        unsafe zone.pointee.realloc = unsafeBitCast(
            originalRealloc.load(ordering: .relaxed), to: ResizeFunction.self)
        unsafe zone.pointee.malloc_type_malloc = unsafeBitCast(
            originalTypedMalloc.load(ordering: .relaxed), to: TypedSizeFunction.self)
        unsafe zone.pointee.malloc_type_calloc = unsafeBitCast(
            originalTypedCalloc.load(ordering: .relaxed), to: TypedCountFunction.self)
    }

    /// The counting `malloc`.
    static let countingMalloc: SizeFunction = { zone, size in
        note()
        let original = unsafe unsafeBitCast(originalMalloc.load(ordering: .relaxed), to: SizeFunction.self)
        return unsafe original(zone, size)
    }

    /// The counting `calloc`.
    static let countingCalloc: CountFunction = { zone, count, size in
        note()
        let original = unsafe unsafeBitCast(originalCalloc.load(ordering: .relaxed), to: CountFunction.self)
        return unsafe original(zone, count, size)
    }

    /// The counting `realloc`.
    static let countingRealloc: ResizeFunction = { zone, block, size in
        note()
        let original = unsafe unsafeBitCast(originalRealloc.load(ordering: .relaxed), to: ResizeFunction.self)
        return unsafe original(zone, block, size)
    }

    /// The counting typed `malloc`.
    static let countingTypedMalloc: TypedSizeFunction = { zone, size, type in
        note()
        let original = unsafe unsafeBitCast(
            originalTypedMalloc.load(ordering: .relaxed), to: TypedSizeFunction.self)
        return unsafe original(zone, size, type)
    }

    /// The counting typed `calloc`.
    static let countingTypedCalloc: TypedCountFunction = { zone, count, size, type in
        note()
        let original = unsafe unsafeBitCast(
            originalTypedCalloc.load(ordering: .relaxed), to: TypedCountFunction.self)
        return unsafe original(zone, count, size, type)
    }
}
