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

        /// The selected faces, which there are only while no object is selected.
        var faces: Set<MapFaceID> = []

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
    private var current: Version { didSet { settle() } }

    /// The version when a drag began, while one is under way.
    private var beforePreview: Version? { didSet { settle() } }

    /// The version that ``settledDocument`` and ``settledSelection`` are of.
    private var settled: Version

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
        settled = Version(document: document)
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

    /// Opens the copy of a map whose changes weren't saved.
    ///
    /// - Parameters:
    ///   - map: What the copy is of.
    ///   - copy: The file with the copy.
    /// - Returns: The session, which has unsaved changes and belongs to the map's own file.
    /// - Throws: ``MapFileError`` when the copy can't be read.
    static func recover(_ map: RecoveredMap, from copy: URL) async throws(MapFileError) -> EditorSession {
        let profile = GameProfile.profile(for: map.game)
        let (document, _) = try await MapFile.read(copy, dialect: profile.map)
        let session = EditorSession(profile: profile, document: document, file: map.file, stamp: map.stamp)
        // No version has this number, so none counts as saved.
        session.savedNumber = -1
        return session
    }

    /// What a copy of the map has to say about it.
    var recoveryLabel: RecoveryFolder.Label {
        RecoveryFolder.Label(game: profile.id.rawValue, path: fileURL?.path(percentEncoded: false), stamp: stamp)
    }

    /// A number that tells the versions of the map apart.
    ///
    /// Undoing a change brings its earlier number back.
    public var version: Int { current.number }

    /// The current version of the map.
    public var document: MapDocument { current.document }

    /// The selected entities, brushes and patches.
    ///
    /// Objects that aren't in the map, or that are in a hidden or locked layer, are left out when it is set. No face stays
    /// selected then.
    public var selection: Set<MapDocument.ObjectID> {
        get { current.selection }
        set {
            current.selection = selectable(newValue, in: current.document)
            if !current.faces.isEmpty { current.faces = [] }
        }
    }

    /// The faces that are selected by themselves.
    ///
    /// Faces that aren't in the map, or that are in a hidden or locked layer, are left out when it is set. No object stays
    /// selected then.
    public var faces: Set<MapFaceID> {
        get { current.faces }
        set {
            current.faces = selectable(newValue, in: current.document)
            if !current.selection.isEmpty { current.selection = [] }
        }
    }

    /// The map without the steps of a drag that is under way.
    ///
    /// Every step of a drag changes ``document`` and ``selection``, so whatever reads them runs again 120 times a second.
    /// What only wants to know what is selected, and not where it is, reads this and ``settledSelection`` instead. They
    /// change when something else is selected and when the drag ends.
    public var settledDocument: MapDocument { settled.document }

    /// The number of ``settledDocument``, as in ``version``.
    public var settledVersion: Int { settled.number }

    /// The selected objects in ``settledDocument``.
    public var settledSelection: Set<MapDocument.ObjectID> { settled.selection }

    /// The selected faces in ``settledDocument``.
    public var settledFaces: Set<MapFaceID> { settled.faces }

    /// The objects that are hidden until ``showAll()``, with the brushes of hidden entities.
    ///
    /// This isn't part of the map: it is neither saved nor undone. Hiding a layer is.
    public internal(set) var hiddenObjects: Set<MapDocument.ObjectID> = []

    /// The group that was gone into, whose objects are selected one by one, or `nil`.
    ///
    /// This isn't part of the map either. The group can be gone, as after Undo; then it counts as none.
    public var openGroup: MapDocument.ObjectID?

    /// The name of the change that ``undo()`` takes back, or `nil` when there is none.
    public var undoName: String? { undoSteps.last?.name }

    /// The name of the change that ``redo()`` makes again, or `nil` when there is none.
    public var redoName: String? { redoSteps.last?.name }

    /// A Boolean value that indicates whether the map isn't the one in the file.
    public var needsSaving: Bool { current.number != savedNumber }

    /// A Boolean value that indicates whether ``settledDocument`` isn't the map in the file.
    ///
    /// Unlike ``needsSaving``, it doesn't change with the steps of a drag.
    public var hasUnsavedChanges: Bool { settled.number != savedNumber }

    /// Changes the map in one undo step.
    ///
    /// - Parameters:
    ///   - name: The change's name, as the Edit menu shows it after “Undo”.
    ///   - change: Changes the map.
    /// - Throws: What `change` throws. The map and the undo steps are then as they were.
    public func edit(
        _ name: String, _ change: (inout MapDocument) throws(MapEditError) -> Void
    ) throws(MapEditError) {
        cancelPreview()
        var document = current.document
        try change(&document)
        undoSteps.append(Step(name: name, version: current))
        redoSteps.removeAll()
        lastNumber += 1
        current = Version(
            document: document, selection: selectable(current.selection, in: document),
            faces: selectable(current.faces, in: document), number: lastNumber)
    }

    /// Whether the map has anything but its world, layers and groups.
    ///
    /// During a drag it is as it was before.
    public var hasObjects: Bool {
        let document = settledDocument
        return document.entities.contains {
            !$0.primitives.isEmpty || !$0.isContainer && $0.id != document.world?.id
        }
    }

    /// Takes back the last change, or ends a drag without one.
    public func undo() {
        guard !isPreviewing else { return cancelPreview() }
        guard let step = undoSteps.popLast() else { return }
        redoSteps.append(Step(name: step.name, version: current))
        restore(step.version)
    }

    /// Makes the last change that was taken back again, or ends a drag without a change.
    public func redo() {
        guard !isPreviewing else { return cancelPreview() }
        guard let step = redoSteps.popLast() else { return }
        undoSteps.append(Step(name: step.name, version: current))
        restore(step.version)
    }

    // MARK: Drags

    /// A Boolean value that indicates whether a drag is under way.
    public var isPreviewing: Bool { beforePreview != nil }

    /// Begins a drag, during which the map shows changes that aren't made yet.
    func beginPreview() {
        cancelPreview()
        beforePreview = current
    }

    /// Shows a change to the map as it was when the drag began.
    ///
    /// - Parameter change: Changes the map and the selection. When it returns `false` or throws, what is shown stays.
    func preview(
        _ change: (inout MapDocument, inout Set<MapDocument.ObjectID>) throws(MapEditError) -> Bool
    ) {
        guard var version = beforePreview else { return }
        guard (try? change(&version.document, &version.selection)) == true else { return }
        lastNumber += 1
        version.number = lastNumber
        // A new brush is selected in place of the faces.
        version.faces = version.selection.isEmpty ? selectable(version.faces, in: version.document) : []
        current = version
    }

    /// Shows the map as it was when the drag began.
    func resetPreview() {
        guard let beforePreview, current.number != beforePreview.number else { return }
        restore(beforePreview)
    }

    /// Ends a drag, and makes what it shows one undo step.
    ///
    /// - Parameter name: The change's name. When nothing changed, there is no step.
    func endPreview(_ name: String) {
        guard let before = beforePreview else { return }
        beforePreview = nil
        guard current.number != before.number else { return }
        undoSteps.append(Step(name: name, version: before))
        redoSteps.removeAll()
    }

    /// Ends a drag and shows the map as it was before it.
    func cancelPreview() {
        resetPreview()
        beforePreview = nil
    }

    /// Returns those of some objects that a version has and that can be selected.
    ///
    /// - Parameters:
    ///   - ids: The objects.
    ///   - document: The version.
    /// - Returns: The ones that are neither hidden nor locked.
    private func selectable(_ ids: Set<MapDocument.ObjectID>, in document: MapDocument) -> Set<MapDocument.ObjectID> {
        document.selectable(ids.subtracting(hiddenObjects))
    }

    /// Returns those of some faces that a version has and that can be selected.
    ///
    /// - Parameters:
    ///   - faces: The faces.
    ///   - document: The version.
    /// - Returns: The ones that are neither hidden nor locked.
    private func selectable(_ faces: Set<MapFaceID>, in document: MapDocument) -> Set<MapFaceID> {
        document.selectable(hiddenObjects.isEmpty ? faces : faces.filter { !hiddenObjects.contains($0.brush) })
    }

    /// Follows the current version, unless only a drag's step came.
    private func settle() {
        let isSameSelection = settled.selection == current.selection && settled.faces == current.faces
        guard !isSameSelection || (beforePreview == nil && settled.number != current.number) else { return }
        settled = current
    }

    /// Makes another version the current one.
    ///
    /// - Parameter version: The version.
    private func restore(_ version: Version) {
        let left = current.document
        current = version
        if !hiddenObjects.isEmpty {
            // What was selected then can be hidden now.
            current.selection.subtract(hiddenObjects)
            current.faces = current.faces.filter { !hiddenObjects.contains($0.brush) }
        }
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
        // A drag that is under way isn't a change yet.
        let version = beforePreview ?? current
        let expected = target == fileURL && !replacingOtherChanges ? stamp : nil
        stamp = try await MapFile.write(version.document, to: target, expecting: expected)
        fileURL = target
        savedNumber = version.number
    }
}
