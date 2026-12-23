// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantBSP
import RadiantFileSystem
import RadiantFoundation
import RadiantTestSupport

@testable import RadiantCollision

/// The port's side of the reference's `patchdump` (Reference/patches/03-patchdump.patch): the same lines, built
/// from ``PatchCollide`` values.
///
/// ```swift
/// let lines = try PatchDump.lines(for: map, path: "maps/training.bsp")
/// ```
enum PatchDump {
    /// The FNV-1a 64-bit offset basis.
    static let offsetBasis: UInt64 = 1_469_598_103_934_665_603

    /// Feeds a 32-bit value's little-endian bytes to an FNV-1a 64-bit hash, as `CM_PatchDumpFnv` does.
    static func feed(_ hash: inout UInt64, _ value: UInt32) {
        for shift in stride(from: 0, to: 32, by: 8) {
            hash = (hash ^ UInt64((value >> UInt32(shift)) & 0xFF)) &* 1_099_511_628_211
        }
    }

    /// Feeds a 64-bit value's little-endian bytes.
    static func feed64(_ hash: inout UInt64, _ value: UInt64) {
        feed(&hash, UInt32(truncatingIfNeeded: value))
        feed(&hash, UInt32(truncatingIfNeeded: value >> 32))
    }

    /// Returns a value in lower-case hexadecimal, padded with zeros.
    static func hex(_ value: UInt64, digits: Int) -> String {
        let text = String(value, radix: 16)
        return String(repeating: "0", count: max(digits - text.count, 0)) + text
    }

    /// Returns the digests of a collide's planes and facets.
    static func digests(of collide: PatchCollide) -> (planes: UInt64, facets: UInt64) {
        var planes = offsetBasis
        for plane in collide.planes {
            for value in [plane.normal.x, plane.normal.y, plane.normal.z, plane.distance] {
                feed(&planes, value.bitPattern)
            }
            feed(&planes, UInt32(plane.signBits))
        }
        var facets = offsetBasis
        for facet in collide.facets {
            feed(&facets, UInt32(truncatingIfNeeded: facet.surfacePlane))
            feed(&facets, UInt32(truncatingIfNeeded: facet.borders.count))
            for border in collide.borders[facet.borders] {
                feed(&facets, UInt32(truncatingIfNeeded: border.plane))
                feed(&facets, UInt32(border.isInward ? 1 : 0))
                feed(&facets, UInt32(border.noAdjust ? 1 : 0))
            }
        }
        return (planes, facets)
    }

    /// Returns the lines the reference's `patchdump` prints for a map: one per patch collide, then the summary.
    ///
    /// - Parameters:
    ///   - map: The map.
    ///   - path: The path the reference was given, such as `maps/training.bsp`.
    /// - Returns: The lines.
    /// - Throws: ``MalformedDataError`` when the map or a patch fails as it would in the reference.
    static func lines(for map: BSPMap, path: String) throws -> [String] {
        var lines: [String] = []
        var all = offsetBasis
        var planeCount = 0
        var facetCount = 0
        let clip = try ClipMap(map: map)
        for (source, collide) in zip(clip.patchSources, clip.patchCollides) {
            let (planes, facets) = digests(of: collide)
            let box = [collide.bounds.minimum, collide.bounds.maximum].flatMap { [$0.x, $0.y, $0.z] }
            let bounds = box.map { hex(UInt64($0.bitPattern), digits: 8) }.joined(separator: " ")
            lines.append(
                "patchdump patch \(source.surface) shader \(source.shader) subdivisions \(source.subdivisions) "
                    + "planes \(collide.planes.count) facets \(collide.facets.count) bounds \(bounds) digest "
                    + "\(hex(planes, digits: 16)) \(hex(facets, digits: 16))")
            feed64(&all, planes)
            feed64(&all, facets)
            planeCount += collide.planes.count
            facetCount += collide.facets.count
        }
        lines.append(
            "patchdump map \(path) surfaces \(map.surfaces.count) patches \(lines.count) planes \(planeCount) "
                + "facets \(facetCount) digest \(hex(all, digits: 16))")
        return lines
    }

    /// Returns the fixture's lines grouped by map: each map's patch lines (if kept) then its summary line.
    ///
    /// - Returns: The lines, by the map path in their summary.
    /// - Throws: The file system's error when the fixture can't be read.
    static func fixture() throws -> [String: [String]] {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/patch-collides.txt")
        var maps: [String: [String]] = [:]
        var pending: [String] = []
        for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
        where !line.hasPrefix("#") {
            pending.append(line)
            if line.hasPrefix("patchdump map ") {
                maps[line.split(separator: " ")[2].description] = pending
                pending = []
            }
        }
        return maps
    }

    /// Opens the retail data's file system and returns a map.
    ///
    /// - Parameters:
    ///   - path: The map's path, such as `maps/training.bsp`.
    ///   - files: The file system.
    /// - Returns: The map.
    /// - Throws: ``MalformedDataError`` when the map is missing or can't be read.
    static func map(_ path: String, in files: GameFiles) throws -> BSPMap {
        guard let bytes = try files.contents(of: path) else {
            throw MalformedDataError(file: path, section: "file", offset: 0, reason: "not found")
        }
        return try BSPMap(bytes: bytes, name: path)
    }

    /// Opens the retail data.
    ///
    /// - Returns: The file system.
    /// - Throws: An error when there is no retail data or it can't be mounted.
    static func retailFiles() throws -> GameFiles {
        guard let fakk = RetailData.directory?.resolvingSymlinksInPath() else {
            throw MalformedDataError(file: "retail data", section: "folder", offset: 0, reason: "not found")
        }
        return try GameFiles(folders: GameFolders(gameFolder: fakk))
    }
}
