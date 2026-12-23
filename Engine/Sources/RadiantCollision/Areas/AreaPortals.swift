// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: cArea_t and clipMap_t's areas, areaPortals and floodvalid (the reference's
// engine/qcommon/cm_local.h); CM_FloodArea_r, CM_FloodAreaConnections, CM_AdjustAreaPortalState,
// CM_ResetAreaPortals, CM_WritePortalState, CM_ReadPortalState, CM_AreasConnected and CM_WriteAreaBits
// (engine/qcommon/cm_test.c)
public import RadiantFoundation

/// The doors between a map's areas, open or shut, and which areas they join (`cm.areaPortals`, `cm.areas`).
///
/// An area portal is a count for each pair of areas: a door opening adds one, closing takes one away, and the
/// two areas are joined while it is above zero. Every change floods the areas again, numbering each group of
/// joined areas from 1 in the order of its lowest area. A new map starts with every door shut (`CM_LoadMap`).
///
/// It is a value apart from the ``ClipMap``, which never changes; the server owns one per map.
///
/// ```swift
/// var areas = AreaPortals(map: clip)
/// try areas.adjust(2, 5, open: true)
/// let joined = try areas.connected(2, 5)  // true
/// ```
public struct AreaPortals: Sendable {
    /// The number of areas.
    public let areaCount: Int
    /// The door counts, row by row: entry `a × areaCount + b` joins `a` to `b` (`areaPortals`).
    public internal(set) var portalCounts: [Int32]
    /// Each area's group: areas with the same number are joined (`floodnum`).
    public internal(set) var floodNumbers: [Int32]
    /// The flood each area was last reached in (`floodvalid`).
    var floodValid: [Int32]
    /// The current flood (`cm.floodvalid`).
    var currentFlood: Int32 = 0

    /// Creates the doors of a map's areas, all shut.
    ///
    /// - Parameter map: The clip map.
    public init(map: ClipMap) { self.init(areaCount: map.areaCount) }

    /// Creates the doors between a number of areas, all shut.
    ///
    /// - Parameter areaCount: The number of areas.
    public init(areaCount: Int) {
        self.areaCount = areaCount
        portalCounts = [Int32](repeating: 0, count: areaCount * areaCount)
        floodNumbers = [Int32](repeating: 0, count: areaCount)
        floodValid = [Int32](repeating: 0, count: areaCount)
        floodConnections()
    }

    /// Opens or closes a door between two areas, then floods again (`CM_AdjustAreaPortalState`).
    ///
    /// A negative area does nothing. Closing a door more times than it was opened leaves a negative count, as
    /// in the reference, which only notes it on the developer console.
    ///
    /// - Parameters:
    ///   - area1: One area.
    ///   - area2: The other.
    ///   - open: Whether the door opens.
    /// - Throws: ``EngineError/drop(_:)`` when an area is out of range or the counts no longer pair up.
    public mutating func adjust(_ area1: Int, _ area2: Int, open: Bool) throws(EngineError) {
        if area1 < 0 || area2 < 0 { return }
        guard area1 < areaCount, area2 < areaCount else {
            throw .drop("CM_ChangeAreaPortalState: bad area number")
        }
        let change: Int32 = open ? 1 : -1
        portalCounts[area1 * areaCount + area2] &+= change
        portalCounts[area2 * areaCount + area1] &+= change
        if let error = floodConnections() { throw error }
    }

    /// Shuts every door (`CM_ResetAreaPortals`).
    public mutating func reset() {
        for index in portalCounts.indices { portalCounts[index] = 0 }
        floodConnections()
    }

    /// Returns `true` if two areas are joined (`CM_AreasConnected`).
    ///
    /// - Parameters:
    ///   - area1: One area.
    ///   - area2: The other.
    ///   - ignoringAreas: Whether every area counts as joined (`cm_noAreas`).
    /// - Returns: `true` if they are in the same group; `false` when either is negative.
    /// - Throws: ``EngineError/drop(_:)`` when an area is out of range.
    public func connected(_ area1: Int, _ area2: Int, ignoringAreas: Bool = false) throws(EngineError) -> Bool {
        if ignoringAreas { return true }
        if area1 < 0 || area2 < 0 { return false }
        guard area1 < areaCount, area2 < areaCount else { throw .drop("area >= cm.numAreas") }
        return floodNumbers[area1] == floodNumbers[area2]
    }

    /// Sets the bit of every area joined to one, for culling what a client can't see (`CM_WriteAreaBits`).
    ///
    /// Bits are added to what `bits` holds, so calls from several viewpoints give the union. Area -1, or
    /// `ignoringAreas`, sets every byte to all ones.
    ///
    /// - Parameters:
    ///   - bits: The bit vector; grown with zeros when shorter than the bytes needed.
    ///   - area: The viewer's area.
    ///   - ignoringAreas: Whether every area counts as joined (`cm_noAreas`).
    /// - Returns: The number of bytes the areas need, `(areaCount + 7) / 8`.
    /// - Throws: ``EngineError/drop(_:)`` when the area is out of range.
    @discardableResult
    public func writeAreaBits(
        into bits: inout [UInt8], area: Int, ignoringAreas: Bool = false
    ) throws(EngineError) -> Int {
        let bytes = (areaCount + 7) >> 3
        if bits.count < bytes { bits += [UInt8](repeating: 0, count: bytes - bits.count) }
        if ignoringAreas || area == -1 {
            // for debugging, send everything
            for index in 0..<bytes { bits[index] = 255 }
            return bytes
        }
        guard area >= 0, area < areaCount else { throw .drop("CM_WriteAreaBits: bad area number \(area)") }
        let flood = floodNumbers[area]
        for other in 0..<areaCount where floodNumbers[other] == flood {
            bits[other >> 3] |= 1 << (other & 7)
        }
        return bytes
    }
}
