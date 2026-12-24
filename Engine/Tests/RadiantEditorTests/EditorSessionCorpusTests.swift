// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantEntities
import RadiantFoundation
import RadiantGames
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantEditor

/// Editing real maps: undo to the same bytes (T2.2), and speed on the largest (T2.7).
@MainActor
@Suite("Editing real maps", .serialized, .tags(.retailData))
struct EditorSessionCorpusTests {
    /// The folder for the test's files.
    private let workspace: TemporaryWorkspace

    /// Makes the folder.
    init() throws { workspace = try TemporaryWorkspace() }

    /// Opens a map from a copy of its file.
    ///
    /// - Parameters:
    ///   - map: The map.
    ///   - corpus: The corpus it is from. Alice and Elite Force II are read by F.A.K.K.²'s rules.
    /// - Returns: The session.
    /// - Throws: ``MapFileError`` when the map can't be read.
    private func open(_ map: MapCorpus.Map, from corpus: MapCorpus) async throws -> EditorSession {
        let url = workspace.root.appending(path: "copy.map")
        try Data(map.bytes).write(to: url)
        return try await EditorSession.open(url, profile: .profile(for: GameID(rawValue: corpus.rawValue) ?? .fakk2))
    }

    /// Moves a brush by some units.
    ///
    /// - Parameters:
    ///   - id: The brush.
    ///   - session: The session.
    /// - Throws: ``MapEditError`` when the map can't hold the brush.
    private func move(_ id: MapDocument.ObjectID, in session: EditorSession) throws {
        try session.edit("Move") { document throws(MapEditError) in
            try document.updatePrimitives([id]) { primitive throws(MapEditError) in
                guard case .brush(var brush) = primitive else { return }
                for index in brush.faces.indices {
                    brush.faces[index].points = brush.faces[index].points.map { $0 + [8, 0, 0.5] }
                }
                primitive = .brush(brush)
            }
        }
    }

    @Test("Edits of every kind are undone to the original bytes and redone to the same map", arguments: MapCorpus.found)
    func undoRedo(corpus: MapCorpus) async throws {
        let maps = try corpus.maps().sorted { $0.bytes.count < $1.bytes.count }
        for map in [maps[maps.count / 2], maps[maps.count - 1]] {
            let session = try await open(map, from: corpus)
            let world = try #require(session.document.world)
            let entity = try #require(session.document.entities.last)
            if let brush = world.brushes.last {
                try move(brush.id, in: session)
                try session.edit("Copy") { document throws(MapEditError) in
                    try document.add([.brush(brush)], to: world.id)
                }
                try session.edit("Group") { document throws(MapEditError) in
                    let layer = try document.addLayer(named: "Test")
                    try document.move([brush.id], toLayer: layer)
                }
                try session.edit("Delete") { document throws(MapEditError) in try document.remove([brush.id]) }
            }
            try session.edit("Set Key") { document throws(MapEditError) in
                try document.updateEntities([world.id]) { entity throws(MapEditError) in
                    try entity.setValue("changed", forKey: "message")
                }
            }
            if entity.id != world.id {
                try session.edit("Delete Entity") { document throws(MapEditError) in try document.remove([entity.id]) }
            }
            let edited = session.document.bytes
            #expect(edited != map.bytes)
            #expect(throws: Never.self) {
                try MapDocument(bytes: edited, file: map.name, dialect: session.profile.map)
            }
            while session.undoName != nil { session.undo() }
            #expect(session.document.bytes == map.bytes, "\(map.name)")
            while session.redoName != nil { session.redo() }
            #expect(session.document.bytes == edited, "\(map.name)")
        }
    }

    @Test(
        "The largest map opens in under a second, and an edit takes under 5 ms",
        .enabled(if: SpeedTests.areMeaningful, "Speed is measured in an optimised build"),
        .enabled(if: InstalledGame.quakeRerelease.directory != nil, "Needs Quake's 2021 release"))
    func speed() async throws {
        let map = try #require(try MapCorpus.quake.maps().max { $0.bytes.count < $1.bytes.count })
        try #require(map.bytes.count > 11_000_000, "the largest map isn't installed")
        let clock = ContinuousClock()
        var session = try await open(map, from: .quake)
        let opening = try await clock.measure { session = try await open(map, from: .quake) }
        let brushes = try #require(session.document.world).brushes
        let edits = try (0..<50).map { index in
            try clock.measure { try move(brushes[index * brushes.count / 50].id, in: session) }
        }.sorted()
        let undo = clock.measure { session.undo() }
        let saving = try await clock.measure { try await session.save() }
        print(
            "\(map.name): opened in \(opening), median edit \(edits[25]), slowest \(edits[49]), undo \(undo), saved in \(saving)"
        )
        #expect(opening < .seconds(1))
        #expect(edits[25] < .milliseconds(5))
    }

    @Test(
        "All issues of a map as large as cemetery are found in under a second, and after an edit sooner (T5.10)",
        .enabled(if: SpeedTests.areMeaningful, "Speed is measured in an optimised build"),
        .enabled(if: MapSources.directory != nil, "Needs Ritual's map sources"))
    func issues() async throws {
        let map = try #require(try MapCorpus.fakk2.maps().first { $0.name.hasSuffix("cemetery.map") })
        let session = try await open(map, from: .fakk2)
        let facts = IssueFacts(catalog: EntityCatalog([try BundledEntities.file(named: "fakk2")]))
        let clock = ContinuousClock()
        var checker = IssueChecker()
        var count = 0
        let whole = await clock.measure { count = await checker.check(session.document, facts: facts).count }
        let brush = try #require(session.document.world?.brushes.first)
        try move(brush.id, in: session)
        let again = await clock.measure { count = await checker.check(session.document, facts: facts).count }
        print("cemetery: \(count) issues in \(whole), and after an edit in \(again)")
        #expect(whole < .seconds(1) && again < .milliseconds(100))
        #expect(checker.checkedCount == 1)
    }
}
