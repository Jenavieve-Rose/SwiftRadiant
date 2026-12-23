// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import Testing

@testable import RadiantMap

/// Maps that TrenchBroom 2026.3-RC1 saved, with layers and groups made in it (T2.6).
///
/// `trenchbroom-layers.map` was made there. ``rearrange(_:)`` changed it, TrenchBroom opened the result, put a group
/// around "Our group", and saved `trenchbroom-nested.map`.
@Suite("TrenchBroom's layers")
struct TrenchBroomLayerTests {
    /// Reads a fixture.
    ///
    /// - Parameter name: The file's name without its extension.
    /// - Returns: The map.
    /// - Throws: `CocoaError` when the file is missing, or the reader's error when it is damaged.
    static func document(_ name: String) throws -> MapDocument {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../Fixtures")
        let bytes = try [UInt8](Data(contentsOf: folder.appending(path: "\(name).map")))
        return try MapDocument(bytes: bytes, file: name, dialect: .everything)
    }

    /// Moves the map's second and third box, its first group and its player start into the two layers, and adds a
    /// layer and a group.
    ///
    /// - Parameter map: The map.
    /// - Throws: ``MapEditError`` when the map can't hold a change.
    static func rearrange(_ map: inout MapDocument) throws {
        let boxes = try #require(map.world).brushes.map(\.id)
        let start = try #require(map.entities.first { $0.className == "info_player_start" })
        let (walls, floor) = (map.layers[1].id, map.layers[2].id)
        try map.move([boxes[1], map.groups[0].id, start.id], toLayer: walls)
        try map.move([boxes[2]], toLayer: floor)
        let new = try map.addLayer(named: "From SwiftRadiant")
        try map.move([boxes[0]], toLayer: new)
        _ = try map.addGroup(named: "Our group", of: [boxes[0]])
    }

    @Test("What TrenchBroom made is read as it was made")
    func read() throws {
        let map = try Self.document("trenchbroom-layers")
        #expect(map.layers.map(\.name) == ["Default Layer", "Hidden walls", "Locked floor"])
        #expect(map.layers.map(\.isHidden) == [false, true, false])
        #expect(map.layers.map(\.isLocked) == [false, false, true])
        #expect(map.groups.map(\.name) == ["Pillar", "Pillar"])
    }

    @Test("Both maps are saved as the same bytes", arguments: ["trenchbroom-layers", "trenchbroom-nested"])
    func bytes(name: String) throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../Fixtures")
        #expect(try Self.document(name).bytes == [UInt8](Data(contentsOf: folder.appending(path: "\(name).map"))))
    }

    @Test("What SwiftRadiant moved is where TrenchBroom found it")
    func roundTrip() throws {
        var ours = try Self.document("trenchbroom-layers")
        try Self.rearrange(&ours)
        let theirs = try Self.document("trenchbroom-nested")
        #expect(theirs.layers.map(\.name) == ours.layers.map(\.name))
        #expect(theirs.layers.map(\.isHidden) == ours.layers.map(\.isHidden))
        #expect(theirs.layers.map(\.isLocked) == ours.layers.map(\.isLocked))
        for (our, their) in zip(ours.layers, theirs.layers) {
            #expect(Self.contents(of: our.id, in: ours) == Self.contents(of: their.id, in: theirs), "\(our.name)")
        }
        let outer = try #require(theirs.groups.first { $0.name == "Outer group" })
        #expect(outer.parent == theirs.layers[3].id)
        #expect(theirs.groups.first { $0.name == "Our group" }?.parent == outer.id)
        let links = theirs.entities.filter { $0.value(forKey: "_tb_name") == "Pillar" }.map {
            $0.value(forKey: "_tb_linked_group_id")
        }
        #expect(links.count == 2 && links[0] != nil && links[0] == links[1])
    }

    /// Describes what is in a layer: each box by its first face and each entity by its place.
    ///
    /// - Parameters:
    ///   - id: The layer.
    ///   - map: The map.
    /// - Returns: The descriptions, sorted.
    private static func contents(of id: MapDocument.ObjectID, in map: MapDocument) -> [String] {
        let members = map.members(of: id)
        let boxes = map.entities.flatMap(\.brushes).filter { members.contains($0.id) }
        let places = map.entities.filter { members.contains($0.id) }.compactMap { $0.value(forKey: "origin") }
        return (boxes.map { "\($0.faces[0].points)" } + places).sorted()
    }
}
