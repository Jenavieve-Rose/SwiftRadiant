// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_FloodArea_r, CM_FloodAreaConnections, CM_WritePortalState and CM_ReadPortalState, the reference's
// engine/qcommon/cm_test.c
public import RadiantFoundation

extension AreaPortals {
    /// Numbers the groups of joined areas again (`CM_FloodAreaConnections`).
    ///
    /// Shut doors and counts that pair up can't fail, so ``init(areaCount:)`` and ``reset()`` ignore the
    /// result; counts read from outside can.
    ///
    /// - Returns: ``EngineError/drop(_:)`` when the counts don't pair up and an area is reached from two
    ///   groups (`FloodArea_r: reflooded`); otherwise, `nil`.
    @discardableResult
    mutating func floodConnections() -> EngineError? {
        // all current floods are now invalid
        currentFlood &+= 1
        var flood: Int32 = 0
        for area in 0..<areaCount where floodValid[area] != currentFlood {
            flood += 1
            guard floodArea(area, flood) else { return .drop("FloodArea_r: reflooded") }
        }
        return nil
    }

    /// Gives an area and every area joined to it a group number (`CM_FloodArea_r`).
    ///
    /// - Parameters:
    ///   - area: The area.
    ///   - flood: The group number.
    /// - Returns: `false` if an area was already in another group of this flood.
    private mutating func floodArea(_ area: Int, _ flood: Int32) -> Bool {
        if floodValid[area] == currentFlood {
            return floodNumbers[area] == flood
        }
        floodNumbers[area] = flood
        floodValid[area] = currentFlood
        let row = area * areaCount
        for other in 0..<areaCount where portalCounts[row + other] > 0 {
            guard floodArea(other, flood) else { return false }
        }
        return true
    }

    /// The door counts as a save stores them: the number of areas, then every count, each a 32-bit
    /// little-endian number (`CM_WritePortalState`).
    public var stateBytes: [UInt8] {
        var writer = ByteWriter()
        writer.write(Int32(truncatingIfNeeded: areaCount))
        for count in portalCounts { writer.write(count) }
        return writer.bytes
    }

    /// Replaces the door counts with ones a save stored, then floods again (`CM_ReadPortalState`).
    ///
    /// Nothing changes when the state is refused.
    ///
    /// - Parameter bytes: The bytes ``stateBytes`` gives.
    /// - Throws: ``EngineError/drop(_:)`` when the number of areas differs from this map's, the bytes are
    ///   short, or the counts don't pair up.
    public mutating func readState(_ bytes: [UInt8]) throws(EngineError) {
        var reader = BinaryReader(bytes, file: "portal state")
        // a short read leaves it unequal to cm.numAreas
        let stored = (try? reader.read(Int32.self)) ?? -1
        guard Int(stored) == areaCount else { throw .drop("numareaportals differs from save game") }
        var copy = self
        for index in copy.portalCounts.indices {
            guard let count = try? reader.read(Int32.self) else { throw .drop("CM_ReadPortalState: short read") }
            copy.portalCounts[index] = count
        }
        if let error = copy.floodConnections() { throw error }
        self = copy
    }
}
