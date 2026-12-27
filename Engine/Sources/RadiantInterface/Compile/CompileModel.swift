// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Observation
import RadiantCompile
import RadiantGames
import RadiantMap

/// The compiles of one open map: what the Compile panel shows.
///
/// A window makes one with its map. ``begin()`` starts a compile, ``compile(_:)`` runs the stages, and
/// ``finish(_:version:)`` ends it.
///
/// ```swift
/// guard compile.begin() else { return }
/// let result = await compile.compile(request)
/// compile.finish(.finished, version: version)
/// ```
@MainActor
@Observable
final class CompileModel {
    /// Where a stage is.
    enum StageState: Equatable {
        /// It hasn't begun.
        case waiting

        /// It runs, and this share of it is done.
        case running(Double)

        /// It is over, after this time.
        case finished(Duration)

        /// The settings leave it out.
        case skipped

        /// The compile ended in it, or before it.
        case ended
    }

    /// How a compile ended.
    enum Outcome: Equatable {
        /// The game has the new map.
        case finished

        /// The map leaks.
        case leaked

        /// Something is wrong, which the messages say.
        case failed

        /// The mapper stopped it.
        case stopped
    }

    /// Something the compiler said.
    struct Message: Identifiable, Equatable {
        /// What a click on a message does.
        enum Subject: Equatable {
            /// It selects an object.
            case object(MapDocument.ObjectID)

            /// It goes to the leak.
            case leak
        }

        /// Its position in the list.
        let id: Int

        /// The words.
        let text: String

        /// What it is about, or `nil`.
        let subject: Subject?

        /// Whether it is good news.
        let isGood: Bool
    }

    /// Something to decide before a file goes into the game's folder.
    enum Question: Equatable {
        /// A file of someone else is in the place, which can be in a bottle.
        case replaces(String, bottle: String? = nil)

        /// The game has a map of this name in its archives.
        case hides(String)
    }

    /// The game.
    let profile: GameProfile

    /// How the map is compiled.
    var settings = CompileSettings()

    /// Where each stage is.
    private(set) var stages: [CompileStage.Kind: StageState] = [:]

    /// What the compiler said.
    private(set) var messages: [Message] = []

    /// How the last compile ended, or `nil` while there was none or one runs.
    private(set) var outcome: Outcome?

    /// Whether a compile is under way, from the first question to the finished file.
    private(set) var isRunning = false

    /// The version of the map that the game has, or `nil` when it has none of this window.
    private(set) var compiledVersion: Int?

    /// How the map that the game has was compiled.
    @ObservationIgnored private var compiledSettings: CompileSettings?

    /// The settings of the compile that runs, or of the last one.
    ///
    /// Whoever changes ``settings`` meanwhile changes them for the next one.
    @ObservationIgnored private(set) var usedSettings = CompileSettings()

    /// The file that the last finished compile wrote, or `nil`.
    ///
    /// Another window or the mapper can have put another one in its place since.
    @ObservationIgnored var compiledFile: WrittenMaps.File?

    /// A Boolean value that indicates whether the map is played as soon as the compile that runs has finished.
    var playsWhenDone = false

    /// A Boolean value that indicates whether Play is under way, from the command until the game was started.
    var isPlaying = false

    /// The compiled map that the game has, to tell a running game what has changed since, or `nil`.
    @ObservationIgnored var live: LiveEntities?

    /// What the mapper has to decide now.
    private(set) var question: Question?

    /// Whoever waits for the answer.
    @ObservationIgnored private var asker: CheckedContinuation<Bool, Never>?

    /// The compile, which Stop cancels.
    @ObservationIgnored private var work: Task<Result<CompiledMap, MapCompileError>, Never>?

    /// Whether the compile was stopped, which has to be kept for the moments when there is no ``work`` to cancel.
    @ObservationIgnored private(set) var isStopped = false

    /// When the stage that runs began.
    @ObservationIgnored private var stageStart = ContinuousClock.now

    /// Creates the state of a map that wasn't compiled yet.
    ///
    /// - Parameter profile: The game.
    init(profile: GameProfile) { self.profile = profile }

    /// Whether the app has a compiler for the game.
    var isAvailable: Bool { MapCompile.isAvailable(for: profile.id) }

    /// The stage that runs, or `nil` when none does.
    var runningStage: CompileStage.Kind? {
        profile.stages.map(\.kind).first { if case .running = stages[$0] { true } else { false } }
    }

    /// Begins a compile with the settings as they are now, which ``finish(_:version:)`` ends.
    ///
    /// - Returns: Whether it could begin: only one runs at a time.
    func begin() -> Bool {
        guard isAvailable, !isRunning else { return false }
        (isRunning, isStopped, outcome, messages, playsWhenDone) = (true, false, nil, [], false)
        usedSettings = settings
        stages = Dictionary(uniqueKeysWithValues: profile.stages.map { ($0.kind, .waiting) })
        return true
    }

    /// Ends a compile.
    ///
    /// - Parameters:
    ///   - outcome: How it ended, or `nil` when it never began.
    ///   - version: The version of the map that the game has now, when it finished.
    func finish(_ outcome: Outcome?, version: Int? = nil) {
        guard isRunning else { return }
        (isRunning, self.outcome) = (false, outcome)
        if outcome == nil { stages = [:] }
        if outcome == .finished { (compiledVersion, compiledSettings) = (version, usedSettings) }
    }

    /// Returns whether the last compile was of a version of the map, with the settings as they are now.
    ///
    /// - Parameter version: The version.
    /// - Returns: `true` if compiling again would change nothing.
    func isCurrent(_ version: Int) -> Bool { compiledVersion == version && compiledSettings == settings }

    /// Stops the compile, or takes back its question.
    ///
    /// The map isn't played either. Also when the last stage has just ended, nothing goes into the game's folder after
    /// this. Only a file whose writing has begun is still finished.
    func stop() {
        (isStopped, playsWhenDone) = (true, false)
        answer(false)
        work?.cancel()
    }

    /// Asks the mapper something.
    ///
    /// - Parameter question: The question.
    /// - Returns: Whether to go on.
    func ask(_ question: Question) async -> Bool {
        answer(false)
        return await withCheckedContinuation { asker in
            self.asker = asker
            self.question = question
        }
    }

    /// Answers the question.
    ///
    /// - Parameter goesOn: Whether to go on.
    func answer(_ goesOn: Bool) {
        let asker = asker
        (self.asker, question) = (nil, nil)
        asker?.resume(returning: goesOn)
    }

    /// Compiles a map and follows the stages.
    ///
    /// - Parameter request: The map.
    /// - Returns: The finished map, or why there is none.
    func compile(_ request: CompileRequest) async -> Result<CompiledMap, MapCompileError> {
        guard !isStopped else { return .failure(.stopped) }
        let (reports, sender) = AsyncStream.makeStream(of: CompileReport.self)
        let work = Task {
            let result = await Result { () async throws(MapCompileError) in
                try await MapCompile.run(request) { sender.yield($0) }
            }
            sender.finish()
            return result
        }
        self.work = work
        for await report in reports { follow(report) }
        let result = await work.value
        self.work = nil
        if isStopped, case .success = result {
            close(with: nil)
            return .failure(.stopped)
        }
        close(with: try? result.get())
        return result
    }

    /// Adds a message.
    ///
    /// - Parameters:
    ///   - text: The words.
    ///   - subject: What it is about, or `nil`.
    ///   - isGood: Whether it is good news.
    func add(_ text: String, about subject: Message.Subject? = nil, isGood: Bool = false) {
        messages.append(Message(id: messages.count, text: text, subject: subject, isGood: isGood))
    }

    /// Shows how far a stage is.
    ///
    /// - Parameter report: The compiler's report.
    private func follow(_ report: CompileReport) {
        if runningStage != report.stage {
            endStage()
            stageStart = .now
        }
        stages[report.stage] = .running(report.fraction)
    }

    /// Ends the stage that runs, as the next one began.
    private func endStage() {
        guard let running = runningStage else { return }
        stages[running] = .finished(stageStart.duration(to: .now))
    }

    /// Shows how every stage ended.
    ///
    /// - Parameter map: The finished map, or `nil`.
    private func close(with map: CompiledMap?) {
        for stage in profile.stages.map(\.kind) {
            if let time = map?.times.first(where: { $0.stage == stage }) {
                stages[stage] = .finished(time.duration)
            } else if map != nil {
                stages[stage] = .skipped
            } else if case .finished = stages[stage] {
                continue
            } else {
                stages[stage] = .ended
            }
        }
    }
}
