// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Undo_Start, Undo_Undo and Undo_Redo, id's q3radiant/Undo.cpp

public import Foundation
public import Observation
public import RadiantGames
public import RadiantMap

/// An open map: its current version, the versions before and after it, the selection and the file.
///
/// Every change goes through ``edit(_:_:)``, which makes one undo step with a name. A step is the whole map as it
/// was, which costs little because versions share what they have in common.
///
/// ```swift
/// let session = try await EditorSession.open(url, profile: .profile(for: .quake3))
/// try session.edit("Delete") { document throws(MapEditError) in try document.remove(session.selection) }
/// session.undo()
/// try await session.save()
/// ```
@MainActor
@Observable
public final class EditorSession {
    /// A version of the map with what was selected in it.
    private struct Version {
        /// The map.
        var document: MapDocument

        /// The selected objects.
        var selection: Set<MapDocument.ObjectID> = []

        /// A number that no other version has, to know which one was saved.
        var number = 0
    }

    /// A version to go back or forward to.
    private struct Step {
        /// The name of the change between that version and the next.
        let name: String

        /// The version.
        let version: Version
    }

    /// The game the map is for.
    public let profile: GameProfile

    /// The file the map was read from or last saved to, or `nil` for a new map.
    public private(set) var fileURL: URL?

    /// The current version.
    private var current: Version

    /// The versions before the current one, the oldest first.
    private var undoSteps: [Step] = []

    /// The versions that were undone, the next one last.
    private var redoSteps: [Step] = []

    /// The number of the newest version.
    private var lastNumber = 0

    /// The number of the version that is in the file.
    private var savedNumber = 0

    /// The file's state when it was last read or written here.
    @ObservationIgnored private var stamp: FileStamp?

    /// Starts a new map.
    ///
    /// - Parameter profile: The game the map is for.
    public convenience init(profile: GameProfile) {
        self.init(profile: profile, document: MapDocument(dialect: profile.map), file: nil, stamp: nil)
    }

    /// Creates a session.
    ///
    /// - Parameters:
    ///   - profile: The game the map is for.
    ///   - document: The map.
    ///   - file: The map's file.
    ///   - stamp: The file's state when the map was read.
    private init(profile: GameProfile, document: MapDocument, file: URL?, stamp: FileStamp?) {
        self.profile = profile
        current = Version(document: document)
        fileURL = file
        self.stamp = stamp
    }

    /// Opens a map.
    ///
    /// The file is read away from the main actor, so a large map doesn't hold up the app.
    ///
    /// - Parameters:
    ///   - url: The map's file.
    ///   - profile: The game the map is for.
    /// - Returns: The session.
    /// - Throws: ``MapFileError`` when the file can't be read or isn't a map.
    public static func open(_ url: URL, profile: GameProfile) async throws(MapFileError) -> EditorSession {
        let (document, stamp) = try await MapFile.read(url, dialect: profile.map)
        return EditorSession(profile: profile, document: document, file: url, stamp: stamp)
    }

    /// A number that tells the versions of the map apart.
    ///
    /// Undoing a change brings its earlier number back.
    public var version: Int { current.number }

    /// The current version of the map.
    public var document: MapDocument { current.document }

    /// The selected entities, brushes and patches.
    ///
    /// Objects that aren't in the map, or that are in a hidden or locked layer, are left out when it is set.
    public var selection: Set<MapDocument.ObjectID> {
        get { current.selection }
        set { current.selection = current.document.selectable(newValue) }
    }

    /// The name of the change that ``undo()`` takes back, or `nil` when there is none.
    public var undoName: String? { undoSteps.last?.name }

    /// The name of the change that ``redo()`` makes again, or `nil` when there is none.
    public var redoName: String? { redoSteps.last?.name }

    /// A Boolean value that indicates whether the map isn't the one in the file.
    public var needsSaving: Bool { current.number != savedNumber }

    /// Changes the map in one undo step.
    ///
    /// - Parameters:
    ///   - name: The change's name, as the Edit menu shows it after “Undo”.
    ///   - change: Changes the map.
    /// - Throws: What `change` throws. The map and the undo steps are then as they were.
    public func edit(
        _ name: String, _ change: (inout MapDocument) throws(MapEditError) -> Void
    ) throws(MapEditError) {
        var document = current.document
        try change(&document)
        undoSteps.append(Step(name: name, version: current))
        redoSteps.removeAll()
        lastNumber += 1
        current = Version(document: document, selection: document.selectable(current.selection), number: lastNumber)
    }

    /// Takes back the last change.
    public func undo() {
        guard let step = undoSteps.popLast() else { return }
        redoSteps.append(Step(name: step.name, version: current))
        restore(step.version)
    }

    /// Makes the last change that was taken back again.
    public func redo() {
        guard let step = redoSteps.popLast() else { return }
        undoSteps.append(Step(name: step.name, version: current))
        restore(step.version)
    }

    /// Makes another version the current one.
    ///
    /// - Parameter version: The version.
    private func restore(_ version: Version) {
        let left = current.document
        current = version
        current.document.avoidIDs(of: left)
    }

    /// Saves the map.
    ///
    /// The map can be edited while it is written; what is saved is the version when saving began. The file is
    /// replaced in one step, so it is never half written.
    ///
    /// - Parameters:
    ///   - url: The file, or `nil` for the one the map came from.
    ///   - replacingOtherChanges: `true` to save even if another program changed the file.
    /// - Throws: ``MapFileError/noFile`` for a new map without `url`, ``MapFileError/changedOnDisk`` when another
    ///   program changed the file, or the error that writing met.
    public func save(to url: URL? = nil, replacingOtherChanges: Bool = false) async throws(MapFileError) {
        guard let target = url ?? fileURL else { throw .noFile }
        let version = current
        let expected = target == fileURL && !replacingOtherChanges ? stamp : nil
        stamp = try await MapFile.write(version.document, to: target, expecting: expected)
        fileURL = target
        savedNumber = version.number
    }
}

extension MapDocument {
    /// Returns those of some identifiers whose objects are in the map and can be selected.
    ///
    /// - Parameter ids: The identifiers.
    /// - Returns: The ones in the map, without those in hidden and locked layers.
    func selectable(_ ids: Set<ObjectID>) -> Set<ObjectID> {
        guard !ids.isEmpty else { return [] }
        var found: Set<ObjectID> = []
        for entity in entities {
            if ids.contains(entity.id) { found.insert(entity.id) }
            for primitive in entity.primitives where ids.contains(primitive.id) { found.insert(primitive.id) }
            if found.count == ids.count { break }
        }
        return found.subtracting(untouchableObjects)
    }
}
