// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantGames
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantEditor

/// What is left of a map when the app ends without closing it (T6.9).
@Suite("Autosave and recovery")
@MainActor
struct RecoveryTests {
    /// A folder of its own for each test.
    private let workspace: TemporaryWorkspace

    /// The map's own file.
    private let file: URL

    /// What the file holds.
    private static let text = "{\n\"classname\" \"worldspawn\"\n}\n"

    /// Where the copies go.
    private var folder: URL { workspace.root.appending(path: "Recovery") }

    init() throws {
        workspace = try TemporaryWorkspace()
        file = try workspace.write(Data(Self.text.utf8), to: "my room.map")
    }

    /// Adds a light.
    ///
    /// - Parameter session: The map.
    /// - Throws: An error when the map can't be changed.
    private func addLight(to session: EditorSession) throws {
        try session.edit("Add") { document throws(MapEditError) in
            try document.addEntity(.init(pairs: [.init(key: "classname", value: "light")]))
        }
    }

    /// Opens the map and changes it.
    ///
    /// - Returns: The map.
    /// - Throws: An error when the map can't be read or changed.
    private func edited() async throws -> EditorSession {
        let session = try await EditorSession.open(file, profile: .profile(for: .fakk2))
        try addLight(to: session)
        return session
    }

    @Test("After the app is gone, the copy opens with the edit, and the map's own file is unchanged")
    func recovers() async throws {
        let session = try await edited()
        await MapAutosave(of: session, in: RecoveryFolder(at: folder)).keep()
        #expect(try Data(contentsOf: file) == Data(Self.text.utf8))

        let recovery = RecoveryFolder(at: folder)
        let copy = try #require(recovery.maps.first)
        #expect(recovery.maps.count == 1 && copy.name == "my room" && copy.game == .fakk2)
        #expect(abs(copy.date.timeIntervalSinceNow) < 60)
        let recovered = try await recovery.open(copy)
        #expect(recovery.maps.isEmpty, "Each copy is offered once")
        #expect(recovered.document.bytes == session.document.bytes)
        #expect(recovered.needsSaving && recovered.hasUnsavedChanges && recovered.fileURL?.path() == file.path())
        #expect(RecoveryFolder(at: folder).maps.count == 1, "It stays until the map is saved")

        try await recovered.save()
        #expect(!recovered.needsSaving)
        #expect(try Data(contentsOf: file) == Data(session.document.bytes))
    }

    @Test("A file that another program changed since isn't replaced without a question")
    func changedSince() async throws {
        await MapAutosave(of: try await edited(), in: RecoveryFolder(at: folder)).keep()
        try Data((Self.text + "// more\n").utf8).write(to: file)
        let recovery = RecoveryFolder(at: folder)
        let recovered = try await recovery.open(try #require(recovery.maps.first))
        await #expect(throws: MapFileError.changedOnDisk) { try await recovered.save() }
    }

    @Test("A new map is kept too, and two copies are both offered")
    func newMaps() async throws {
        let recovery = RecoveryFolder(at: folder)
        let new = EditorSession(profile: .profile(for: .quake))
        await MapAutosave(of: new, in: recovery).keep()
        #expect(RecoveryFolder(at: folder).maps.isEmpty, "Nothing was changed")
        try addLight(to: new)
        await MapAutosave(of: new, in: recovery).keep()
        await MapAutosave(of: try await edited(), in: recovery).keep()
        let next = RecoveryFolder(at: folder)
        #expect(Set(next.maps.map(\.name)) == ["Untitled", "my room"])
        next.delete(try #require(next.maps.first { $0.file == nil }))
        #expect(next.maps.map(\.name) == ["my room"])
        #expect(RecoveryFolder(at: folder).maps.map(\.name) == ["my room"])
    }

    @Test("A copy that is being opened isn't offered again, unless it can't be opened")
    func offers() async throws {
        await MapAutosave(of: try await edited(), in: RecoveryFolder(at: folder)).keep()
        let new = EditorSession(profile: .profile(for: .quake))
        try addLight(to: new)
        await MapAutosave(of: new, in: RecoveryFolder(at: folder)).keep()
        let recovery = RecoveryFolder(at: folder)
        let all = recovery.maps
        let copy = try #require(all.last)
        #expect(recovery.take(copy) && recovery.maps == [all[0]])
        #expect(!recovery.take(copy), "A second click comes too late")
        try FileManager.default.removeItem(at: RecoveryFolder.mapFile(of: copy.id, in: folder))
        await #expect(throws: MapFileError.self) { try await recovery.open(copy) }
        recovery.putBack(copy)
        recovery.putBack(copy)
        #expect(recovery.maps == all)
    }

    @Test("Quitting waits for a copy that is being written, and leaves none")
    func quits() async throws {
        let autosave = MapAutosave(of: try await edited(), in: RecoveryFolder(at: folder))
        let keeping = Task { await autosave.keep() }
        for _ in 0..<1000 where autosave.writing == nil { await Task.yield() }
        #expect(autosave.writing != nil)
        await autosave.finish()
        #expect(autosave.writing == nil && RecoveryFolder(at: folder).maps.isEmpty)
        await keeping.value
        #expect(RecoveryFolder(at: folder).maps.isEmpty)
    }

    @Test("A change is kept after a while, and saving, undoing and closing delete the copy")
    func follows() async throws {
        let session = try await EditorSession.open(file, profile: .profile(for: .fakk2))
        let autosave = MapAutosave(of: session, in: RecoveryFolder(at: folder), delay: .milliseconds(20))
        let following = Task { await autosave.follow() }
        defer { following.cancel() }
        for step in 0..<2 {
            try addLight(to: session)
            try await wait { $0.count == 1 }
            if step == 0 { session.undo() } else { try await session.save() }
            try await wait(for: \.isEmpty)
        }
        try addLight(to: session)
        try await wait { $0.count == 1 }
        autosave.end()
        #expect(RecoveryFolder(at: folder).maps.isEmpty)
        await autosave.keep()
        #expect(RecoveryFolder(at: folder).maps.isEmpty)
    }

    /// Waits until the folder is as it should be.
    ///
    /// - Parameter isRight: Whether these copies are.
    /// - Throws: An error when that takes more than ten seconds.
    private func wait(for isRight: ([RecoveredMap]) -> Bool) async throws {
        let limit = ContinuousClock.now + .seconds(10)
        while !isRight(RecoveryFolder(at: folder).maps) {
            try #require(ContinuousClock.now < limit)
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
