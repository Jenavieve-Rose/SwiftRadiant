// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantGames
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantEditor

/// The open map: named undo and redo, the selection, and saving.
@MainActor
@Suite("Editor session")
struct EditorSessionTests {
    /// A Quake map with two brushes and a light.
    static let text = """
        {
        "classname" "worldspawn"
        {
        ( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) wall 0 0 0 1 1
        }
        {
        ( 8 0 0 ) ( 8 1 0 ) ( 8 0 1 ) floor 0 0 0 1 1
        }
        }
        {
        "classname" "light"
        }

        """

    /// The folder for the test's files.
    private let workspace: TemporaryWorkspace

    /// Makes the folder.
    init() throws { workspace = try TemporaryWorkspace() }

    /// Opens ``text`` from a file of its own.
    ///
    /// - Returns: The session.
    private func open() async throws -> EditorSession {
        let url = workspace.root.appending(path: "test.map")
        try Data(Self.text.utf8).write(to: url)
        return try await EditorSession.open(url, profile: .profile(for: .quake))
    }

    /// Sets a key of the light.
    ///
    /// - Parameters:
    ///   - session: The session.
    ///   - value: The brightness.
    /// - Throws: `MapEditError` for a value that a map can't hold.
    private func setLight(of session: EditorSession, to value: String) throws {
        let light = session.document.entities[1].id
        try session.edit("Set Light") { document throws(MapEditError) in
            try document.updateEntities([light]) { entity throws(MapEditError) in
                try entity.setValue(value, forKey: "light")
            }
        }
    }

    @Test("Undo and redo go through the named steps, and undo to the start gives the original bytes")
    func undo() async throws {
        let session = try await open()
        #expect(session.undoName == nil && session.redoName == nil && !session.needsSaving)
        try setLight(of: session, to: "200")
        let edited = session.document.bytes
        let brush = try #require(session.document.world).brushes[0].id
        try session.edit("Delete Brush") { document throws(MapEditError) in try document.remove([brush]) }
        let last = session.document.bytes
        #expect(session.undoName == "Delete Brush" && session.needsSaving)

        session.undo()
        #expect(session.document.bytes == edited)
        #expect(session.undoName == "Set Light" && session.redoName == "Delete Brush")
        session.undo()
        #expect(session.document.bytes == Array(Self.text.utf8))
        #expect(session.undoName == nil && !session.needsSaving)
        session.undo()
        session.redo()
        session.redo()
        #expect(session.document.bytes == last)
        #expect(session.redoName == nil)
    }

    @Test("A new edit ends the redo steps, and its objects are new ones")
    func editAfterUndo() async throws {
        let session = try await open()
        var ids: [MapDocument.ObjectID] = []
        for _ in 0..<2 {
            try session.edit("Add Light") { document throws(MapEditError) in
                let light = MapDocument.Entity(pairs: [MapDocument.Pair(key: "classname", value: "light")])
                ids.append(try document.addEntity(light))
            }
            session.undo()
        }
        #expect(ids[0] != ids[1])
        try setLight(of: session, to: "1")
        #expect(session.redoName == nil)
    }

    @Test("An edit that fails leaves everything as it was")
    func failedEdit() async throws {
        let session = try await open()
        #expect(throws: MapEditError.unwritableText("\"")) { try setLight(of: session, to: "\"") }
        #expect(session.undoName == nil && !session.needsSaving)
    }

    @Test("The selection holds only objects in the map, and undo brings it back")
    func selection() async throws {
        let session = try await open()
        let brushes = try #require(session.document.world).brushes.map(\.id)
        session.selection = Set(brushes)
        try session.edit("Delete Brush") { document throws(MapEditError) in try document.remove([brushes[0]]) }
        #expect(session.selection == [brushes[1]])
        session.selection = [brushes[0]]
        #expect(session.selection.isEmpty)
        session.undo()
        #expect(session.selection == Set(brushes))
    }

    @Test("What is in a locked layer can't be selected, and locking it ends its selection")
    func lockedLayer() async throws {
        let session = try await open()
        let brush = try #require(session.document.world).brushes[0].id
        var layer = MapDocument.ObjectID?.none
        try session.edit("Add Layer") { document throws(MapEditError) in
            let added = try document.addLayer(named: "Walls")
            try document.move([brush], toLayer: added)
            layer = added
        }
        session.selection = [brush]
        #expect(session.selection == [brush])
        let walls = try #require(layer)
        try session.edit("Lock Layer") { document throws(MapEditError) in try document.setLocked(true, layer: walls) }
        #expect(session.selection.isEmpty)
        session.selection = [brush]
        #expect(session.selection.isEmpty)
    }

    @Test("Saving writes the file, and undoing past it needs saving again")
    func save() async throws {
        let session = try await open()
        let url = try #require(session.fileURL)
        try setLight(of: session, to: "200")
        try await session.save()
        #expect(try Data(contentsOf: url) == Data(session.document.bytes))
        #expect(!session.needsSaving)
        session.undo()
        #expect(session.needsSaving)
        try await session.save()
        #expect(try Data(contentsOf: url) == Data(Self.text.utf8))
    }

    @Test("A file that another program changed is not overwritten unasked")
    func changedOnDisk() async throws {
        let session = try await open()
        let url = try #require(session.fileURL)
        try setLight(of: session, to: "200")
        let other = Data("somebody else's work".utf8)
        try other.write(to: url)
        await #expect(throws: MapFileError.changedOnDisk) { try await session.save() }
        #expect(try Data(contentsOf: url) == other)
        #expect(session.needsSaving)
        try await session.save(replacingOtherChanges: true)
        #expect(try Data(contentsOf: url) == Data(session.document.bytes))
    }

    @Test("Saving through a link changes the file it leads to and keeps the link")
    func saveThroughLink() async throws {
        _ = try await open()
        let file = workspace.root.appending(path: "test.map")
        let link = workspace.root.appending(path: "link.map")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        let session = try await EditorSession.open(link, profile: .profile(for: .quake))
        try setLight(of: session, to: "200")
        try await session.save()
        #expect(try Data(contentsOf: file) == Data(session.document.bytes))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == file.path)
    }

    @Test("A new map has no file until it is saved to one")
    func newMap() async throws {
        let session = EditorSession(profile: .profile(for: .quake3))
        #expect(session.document.world?.className == "worldspawn")
        await #expect(throws: MapFileError.noFile) { try await session.save() }
        let url = workspace.root.appending(path: "new.map")
        try await session.save(to: url)
        #expect(session.fileURL == url && !session.needsSaving)
        #expect(throws: Never.self) { try MapDocument(bytes: session.document.bytes, file: "", dialect: .everything) }
    }

    @Test("A missing or damaged map says what is wrong")
    func badFiles() async throws {
        let url = workspace.root.appending(path: "bad.map")
        await #expect(throws: MapFileError.self) {
            try await EditorSession.open(url, profile: .profile(for: .quake))
        }
        try Data("{\n{\n".utf8).write(to: url)
        let error = await #expect(throws: MapFileError.self) {
            try await EditorSession.open(url, profile: .profile(for: .quake))
        }
        #expect(error?.description == "bad.map can't be read: line 3, the file ends too early.")
    }
}
