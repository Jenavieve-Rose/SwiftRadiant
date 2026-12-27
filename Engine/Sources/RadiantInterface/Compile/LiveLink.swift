// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Observation
import RadiantCompile
import RadiantEditor

/// Tells the game that was started in a map what has changed in the map since.
///
/// While the game runs, a changed version of the map is compared with the compiled one shortly after the mapper lets go,
/// and the difference goes into a file that the game reads. A game that has read it answers in a file beside it.
///
/// ```swift
/// let file = try link.prepare(entities)
/// let game = try await launcher.start(program, arguments: words(file))
/// link.follow { game.isRunning }
/// ```
@MainActor
@Observable
final class LiveLink {
    /// How far the game is.
    enum State {
        /// None runs.
        case off

        /// One was started, and hasn't said yet that it reads the file.
        case started

        /// It has the changes, or will have them in a moment.
        case following
    }

    /// How far the game is.
    private(set) var state = State.off

    /// What is different from the map that the game was started in.
    private(set) var changes = LiveEntities.Changes()

    /// The map.
    @ObservationIgnored private let session: EditorSession

    /// The folder for the file.
    @ObservationIgnored private let folder: URL

    /// The time between two looks at the map, after which a change goes to the game.
    @ObservationIgnored private let interval: Duration

    /// The map that the game was started in, with the file.
    @ObservationIgnored private var started: (entities: LiveEntities, file: URL)?

    /// The same for a game that is about to start, or `nil`.
    @ObservationIgnored private var next: (entities: LiveEntities, file: URL)?

    /// The number of the file's contents.
    @ObservationIgnored private var revision = 1

    /// The version of the map that the file is of.
    @ObservationIgnored private var sentVersion: Int?

    /// What looks at the map and at the answer while the game runs.
    @ObservationIgnored private var work: Task<Void, Never>?

    /// Creates a link without a game.
    ///
    /// - Parameters:
    ///   - session: The map.
    ///   - folder: The folder for the file.
    ///   - interval: The time between two looks at the map.
    init(
        of session: EditorSession, in folder: URL = FileManager.default.temporaryDirectory,
        interval: Duration = .milliseconds(200)
    ) {
        (self.session, self.folder, self.interval) = (session, folder, interval)
    }

    /// Whether the mapper has to play again to see everything that has changed.
    var needsNewGame: Bool { changes.needsCompile || state == .started && changes.areForGame }

    /// Makes the file for a game that is about to start.
    ///
    /// The last game is followed until ``follow(while:)``, as it can go on when the next one doesn't start. Call
    /// ``discard()`` then.
    ///
    /// - Parameter entities: The compiled map that the game will load.
    /// - Returns: The file.
    /// - Throws: The system's error when the file can't be written.
    func prepare(_ entities: LiveEntities) throws -> URL {
        discard()
        let file = folder.appending(path: "SwiftRadiant-\(UUID().uuidString).changes")
        try Data(entities.file(LiveEntities.Changes(), revision: 1)).write(to: file, options: .atomic)
        next = (entities, file)
        return file
    }

    /// Deletes the file of a game that didn't start after all.
    func discard() {
        if let next { Self.delete(next.file) }
        next = nil
    }

    /// Follows the map until the game that has just started ends, and no longer for the last one.
    ///
    /// Without a file from ``prepare(_:)``, the game can't take changes and isn't followed.
    ///
    /// - Parameter isRunning: Returns whether the game that was started still runs.
    func follow(while isRunning: @escaping @MainActor () -> Bool) {
        unfollow()
        guard let started = next else { return }
        (self.started, next) = (started, nil)
        (state, revision, sentVersion) = (.started, 1, nil)
        work = Task { [weak self, interval] in
            var seen: Int?
            while !Task.isCancelled, isRunning() {
                guard let self else { return }
                let version = session.settledVersion
                if version == seen, version != sentVersion { await send(version, to: started.file, started.entities) }
                seen = version
                readAnswer(beside: started.file)
                do { try await Task.sleep(for: interval) } catch { return }
            }
            if !Task.isCancelled { self?.unfollow() }
        }
    }

    /// Ends the link, as the map is closed, and deletes the files.
    func end() {
        discard()
        unfollow()
    }

    /// Follows the map no longer, as the game has ended, and deletes its files.
    private func unfollow() {
        work?.cancel()
        work = nil
        if let started { Self.delete(started.file) }
        (started, state, changes) = (nil, .off, LiveEntities.Changes())
    }

    /// Deletes a game's file, and its answer.
    ///
    /// - Parameter file: The file.
    private static func delete(_ file: URL) {
        for file in [file, file.appendingPathExtension("answer")] { try? FileManager.default.removeItem(at: file) }
    }

    /// Writes what is different now, if it isn't what the file says.
    ///
    /// - Parameters:
    ///   - version: The version of the map.
    ///   - file: The file.
    ///   - entities: The compiled map.
    private func send(_ version: Int, to file: URL, _ entities: LiveEntities) async {
        let document = session.settledDocument
        let changes = await Self.work { entities.changes(in: document) }
        // The game or the map can be closed meanwhile.
        guard started?.file == file else { return }
        sentVersion = version
        guard changes != self.changes else { return }
        self.changes = changes
        revision += 1
        do {
            try Data(entities.file(changes, revision: revision)).write(to: file, options: .atomic)
        } catch {
            // The panel must not say that the game follows when nothing reaches it.
            unfollow()
        }
    }

    /// Notes whether the game has answered.
    ///
    /// - Parameter file: The file that the answer is beside.
    private func readAnswer(beside file: URL) {
        guard state == .started,
            let answer = try? String(contentsOf: file.appendingPathExtension("answer"), encoding: .utf8),
            Int(answer.trimmingCharacters(in: .whitespacesAndNewlines)) != nil
        else { return }
        state = .following
    }

    /// Does something away from the main actor.
    ///
    /// - Parameter body: What to do.
    /// - Returns: What came of it.
    @concurrent
    private nonisolated static func work<Value: Sendable>(_ body: @Sendable () -> Value) async -> Value { body() }
}
