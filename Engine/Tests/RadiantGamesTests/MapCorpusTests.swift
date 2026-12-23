// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantMap

/// The map sources on this computer, read by their games' own rules (T2.1 to T2.4).
@Suite("Map sources", .tags(.retailData))
struct MapCorpusTests {
    /// Returns the rules for a corpus's maps.
    ///
    /// Alice and Elite Force II have no profile yet. Their formats grew from F.A.K.K.²'s.
    ///
    /// - Parameter corpus: The corpus.
    /// - Returns: The rules.
    static func dialect(for corpus: MapCorpus) -> MapDialect {
        switch corpus {
        case .fakk2, .alice, .eliteForce2: GameProfile.fakk2.map
        case .quake3: GameProfile.quake3.map
        case .quake2: GameProfile.quake2.map
        case .quake: GameProfile.quake.map
        }
    }

    /// Checks every map of a corpus, several at a time.
    ///
    /// - Parameters:
    ///   - corpus: The corpus.
    ///   - check: Returns what is wrong with a map, or `nil`.
    /// - Throws: An error for an archive that can't be read.
    private func checkAll(
        of corpus: MapCorpus, _ check: @escaping @Sendable (MapCorpus.Map, MapDialect) throws -> String?
    ) async throws {
        let dialect = Self.dialect(for: corpus)
        let maps = try corpus.maps()
        #expect(!maps.isEmpty)
        let problems = await withTaskGroup { group in
            for map in maps {
                group.addTask {
                    do { return try check(map, dialect).map { "\(map.name): \($0)" } } catch { return "\(error)" }
                }
            }
            return await group.reduce(into: [String]()) { if let problem = $1 { $0.append(problem) } }
        }
        #expect(problems.isEmpty)
    }

    @Test(
        "Every map is saved as the same bytes, and moving a brush changes only that brush", arguments: MapCorpus.found)
    func saves(corpus: MapCorpus) async throws {
        try await checkAll(of: corpus) { map, dialect in
            let document = try MapDocument(bytes: map.bytes, file: map.name, dialect: dialect)
            guard document.bytes == map.bytes else { return "other bytes" }
            return try Self.problemAfterEdit(document, map)
        }
    }

    /// Moves a map's middle brush and checks what is saved.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - map: The map's file.
    /// - Returns: What is wrong, or `nil`.
    /// - Throws: `MalformedDataError` when the saved map can't be read.
    private static func problemAfterEdit(_ document: MapDocument, _ map: MapCorpus.Map) throws -> String? {
        let brushes = document.entities.flatMap(\.brushes)
        guard !brushes.isEmpty else { return nil }
        let brush = brushes[brushes.count / 2]
        guard let start = brush.opening?.bytes.startIndex, let end = brush.closing?.bytes.endIndex else {
            return "a brush without its text"
        }
        var edited = document
        var moved: [MapDocument.Face] = []
        try edited.updatePrimitives([brush.id]) { primitive throws(MapEditError) in
            guard case .brush(var brush) = primitive else { return }
            for index in brush.faces.indices {
                brush.faces[index].points = brush.faces[index].points.map { $0 + [8, -0.125, 1.0 / 3] }
            }
            moved = brush.faces
            primitive = .brush(brush)
        }
        let bytes = edited.bytes
        guard bytes != map.bytes, bytes[..<start] == map.bytes[..<start],
            bytes.suffix(map.bytes.count - end) == map.bytes[end...]
        else { return "bytes outside the brush changed" }
        let again = try MapDocument(bytes: bytes, file: map.name, dialect: document.dialect)
        let brushAgain = again.entities.flatMap(\.brushes)[brushes.count / 2]
        return brushAgain.faces == moved ? nil : "the brush reads back as another one"
    }

    @Test("The compiler's reader finds the same in Ritual's maps", MapSources.enabled)
    func sameAsCompiler() async throws {
        try await checkAll(of: .fakk2) { map, dialect in
            let document = try MapDocument(bytes: map.bytes, file: map.name, dialect: dialect)
            let source = try MapSource(bytes: map.bytes, file: map.name)
            guard document.entities.count == source.entities.count else { return "another number of entities" }
            for (index, pair) in zip(document.entities, source.entities).enumerated() where !Self.isSame(pair.0, pair.1)
            {
                return "entity \(index) differs"
            }
            return nil
        }
    }

    /// Returns `true` if both readers say the same about an entity; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - entity: The editor's entity.
    ///   - source: The compiler's entity.
    /// - Returns: `true` if the pairs, faces and patches are equal.
    private static func isSame(_ entity: MapDocument.Entity, _ source: MapEntity) -> Bool {
        let primitives = entity.primitives.map { primitive -> MapPrimitive? in
            switch primitive {
            case .unknown: nil
            case .patch(let patch): patch.unknownWords.isEmpty ? .patch(patch.shape) : nil
            case .brush(let brush):
                .brush(
                    MapBrush(
                        sides: brush.faces.compactMap { face in
                            guard case .standard(let placement) = face.projection, face.unknownWords.isEmpty else {
                                return nil
                            }
                            return MapBrushSide(
                                points: [face.points.first, face.points.second, face.points.third],
                                texture: face.texture, projection: placement, flags: face.flags,
                                settings: face.settings)
                        }))
            }
        }
        return primitives == source.primitives.map(Optional.some)
            && entity.pairs.map { [$0.key, $0.value] } == source.pairs.map { [$0.key, $0.value] }
    }
}
