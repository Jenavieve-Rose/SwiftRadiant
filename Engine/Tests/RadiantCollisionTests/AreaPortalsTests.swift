// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantCollision

/// The doors between areas: flooding, area bits and saved state.
@Suite("Area portals")
struct AreaPortalsTests {
    @Test("Opening doors joins areas and floods them in order of their lowest area")
    func flood() throws {
        var areas = AreaPortals(areaCount: 4)
        #expect(areas.floodNumbers == [1, 2, 3, 4])
        try areas.adjust(1, 3, open: true)
        #expect(areas.floodNumbers == [1, 2, 3, 2])
        #expect(try areas.connected(3, 1) && !areas.connected(0, 1) && !areas.connected(-1, -1))
        try areas.adjust(1, 3, open: true)
        try areas.adjust(1, 3, open: false)
        #expect(try areas.connected(1, 3))
        try areas.adjust(1, 3, open: false)
        #expect(try !areas.connected(1, 3))
        try areas.adjust(-1, 2, open: true)
        #expect(throws: EngineError.self) { try areas.adjust(0, 4, open: true) }
        #expect(throws: EngineError.self) { try areas.connected(0, 4) }
        #expect(try areas.connected(0, 4, ignoringAreas: true))
    }

    @Test("Area bits set every area joined to the viewer's, or all of them for area -1")
    func areaBits() throws {
        var areas = AreaPortals(areaCount: 10)
        try areas.adjust(0, 9, open: true)
        var bits: [UInt8] = []
        #expect(try areas.writeAreaBits(into: &bits, area: 9) == 2)
        #expect(bits == [0b1, 0b10])
        try areas.writeAreaBits(into: &bits, area: 4)
        #expect(bits == [0b1_0001, 0b10])
        try areas.writeAreaBits(into: &bits, area: -1)
        #expect(bits == [255, 255])
        #expect(throws: EngineError.self) { try areas.writeAreaBits(into: &bits, area: 10) }
    }

    @Test("Saved door counts round-trip, and a save for another map is refused unchanged")
    func savedState() throws {
        var areas = AreaPortals(areaCount: 3)
        try areas.adjust(0, 2, open: true)
        let saved = areas.stateBytes
        #expect(saved.count == 4 + 9 * 4 && saved.prefix(4) == [3, 0, 0, 0])
        areas.reset()
        #expect(areas.floodNumbers == [1, 2, 3])
        try areas.readState(saved)
        #expect(areas.floodNumbers == [1, 2, 1] && areas.stateBytes == saved)
        var other = AreaPortals(areaCount: 2)
        #expect(throws: EngineError.drop("numareaportals differs from save game")) { try other.readState(saved) }
        #expect(other.floodNumbers == [1, 2])
    }

    @Test("Counts that don't pair up are refused as a reflood")
    func reflood() throws {
        var bytes = AreaPortals(areaCount: 2).stateBytes
        bytes[4 + 2 * 4] = 1  // area 1 to area 0 only
        var areas = AreaPortals(areaCount: 2)
        #expect(throws: EngineError.drop("FloodArea_r: reflooded")) { try areas.readState(bytes) }
        #expect(areas.floodNumbers == [1, 2])
    }
}
