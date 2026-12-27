// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation
import Observation

/// Keeps a copy of an open map while it has unsaved changes.
///
/// ```swift
/// let autosave = MapAutosave(of: session, in: recovery)
/// await autosave.follow()
/// ```
@MainActor
public final class MapAutosave {
    /// The map.
    private let session: EditorSession

    /// Where the copy goes.
    private let folder: URL

    /// The copy.
    private let id: UUID

    /// How long after a change the copy is made.
    private let delay: Duration

    /// The version that is in the copy, or `nil`.
    private var keptVersion: Int?

    /// Whether the map is closed.
    private var hasEnded = false

    /// The copy that is being written, which gives whether that went well, or `nil` when none is.
    private(set) var writing: Task<Bool, Never>?

    /// Creates an autosave that has kept nothing yet.
    ///
    /// - Parameters:
    ///   - session: The map.
    ///   - recovery: The folder for the copy.
    ///   - id: The copy the map was opened from, which this one takes the place of.
    ///   - delay: How long after a change the copy is made. Changes in that time go into the same copy.
    public init(
        of session: EditorSession, in recovery: RecoveryFolder, id: UUID = UUID(), delay: Duration = .seconds(30)
    ) {
        self.session = session
        folder = recovery.folder
        self.id = id
        self.delay = delay
    }

    /// Keeps the copy up to date until the task is cancelled.
    public func follow() async {
        let versions = Observations { [session] in session.hasUnsavedChanges ? session.settledVersion : nil }
        for await version in versions {
            guard let version else {
                delete()
                continue
            }
            guard version != keptVersion else { continue }
            do { try await Task.sleep(for: delay) } catch { return }
            await keep()
        }
    }

    /// Makes the copy now, if there is anything to keep.
    ///
    /// One that can't be written is tried again after the next change.
    public func keep() async {
        guard !hasEnded, session.hasUnsavedChanges, session.settledVersion != keptVersion else { return }
        let version = session.settledVersion
        let writing = Task { [document = session.settledDocument, label = session.recoveryLabel, id, folder] in
            (try? await RecoveryFolder.write(document, label: label, of: id, in: folder)) != nil
        }
        self.writing = writing
        let isKept = await writing.value
        self.writing = nil
        // The map can be saved or closed meanwhile.
        guard !hasEnded, session.hasUnsavedChanges else { return delete() }
        if isKept { keptVersion = version }
    }

    /// Deletes the copy, as the map was saved.
    public func delete() {
        keptVersion = nil
        RecoveryFolder.delete(id, in: folder)
    }

    /// Deletes the copy for good, also one that is being written, as the app quits.
    ///
    /// After this no copy comes back, even when the app ends at once.
    public func finish() async {
        end()
        guard let writing else { return }
        _ = await writing.value
        self.writing = nil
        delete()
    }

    /// Deletes the copy for good, as the map is closed.
    public func end() {
        hasEnded = true
        delete()
    }
}
