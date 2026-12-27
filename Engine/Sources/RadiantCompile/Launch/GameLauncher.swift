// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import Foundation

/// Why a game wasn't started.
public enum GameLaunchError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The program is gone.
    case missing(String)

    /// The mapper started it, so it isn't the editor's to end.
    case inTheWay(String)

    /// It was asked to quit and hasn't.
    case stillRunning(String)

    /// CrossOver isn't on this Mac.
    case noCrossOver

    /// The system didn't start it, with its reason.
    case refused(String, reason: String)

    /// What went wrong, and what to do.
    public var description: String {
        switch self {
        case .missing(let name): "\(name) isn’t there any more. Choose what to play with in the Games window."
        case .inTheWay(let name): "\(name) is already running. Quit it, then play again."
        case .stillRunning(let name): "\(name) is still closing the last map. Quit it, then play again."
        case .noCrossOver: "CrossOver isn’t installed, and the program is in one of its bottles."
        case .refused(let name, let reason): "\(name) can’t be started: \(reason)"
        }
    }
}

/// Starts games, and ends the one it started before.
///
/// A game that is running takes no new map from outside, so it has to end first. One that the mapper started by hand is
/// never ended.
///
/// ```swift
/// try await launcher.start(program, arguments: words)
/// ```
@MainActor
public final class GameLauncher {
    /// A function that opens an app with its words and returns it once it runs.
    package typealias Opener =
        @MainActor (_ program: GameProgram, _ arguments: [String]) async throws(GameLaunchError) -> any RunningGame

    /// The function that opens an app, or `nil` for the system.
    private let opener: Opener?

    /// How long a game has to end after it was asked to.
    private let patience: Duration

    /// The game that was started last.
    private var game: (any RunningGame)?

    /// Creates a launcher that has started nothing yet.
    public convenience init() { self.init(after: nil) }

    /// Creates a launcher.
    ///
    /// - Parameters:
    ///   - game: The game that was started last.
    ///   - patience: How long it has to end after it was asked to.
    ///   - opener: The function that opens an app, or `nil` for the system. Tests give one of their own.
    package init(after game: (any RunningGame)?, patience: Duration = .seconds(10), opener: Opener? = nil) {
        self.game = game
        self.patience = patience
        self.opener = opener
    }

    /// Starts a game, after ending the one that was started before.
    ///
    /// - Parameters:
    ///   - program: What to start.
    ///   - arguments: Its words.
    /// - Returns: The game, which tells whether it still runs.
    /// - Throws: ``GameLaunchError``.
    @discardableResult
    public func start(
        _ program: GameProgram, arguments: [String]
    ) async throws(GameLaunchError) -> any RunningGame {
        guard program.exists else { throw .missing(program.name) }
        try await endLast()
        let started: any RunningGame =
            switch program {
            case .app:
                // Not `opener ?? Self.openApp`: Swift 6.4.3 crashes on that with a typed error.
                if let opener {
                    try await opener(program, arguments)
                } else {
                    try await Self.openApp(program, arguments: arguments)
                }
            case .bottled(_, let bottle): try await BottledGame(program, in: bottle, arguments: arguments)
            }
        game = started
        return started
    }

    /// Ends the game that was started before, if it still runs.
    ///
    /// - Throws: ``GameLaunchError/stillRunning(_:)`` when it goes on, such as for a question of its own.
    func endLast() async throws(GameLaunchError) {
        guard let last = game else { return }
        if last.isRunning {
            await last.quit()
            let limit = ContinuousClock.now + patience
            while last.isRunning {
                guard .now < limit else { throw .stillRunning(last.name) }
                do { try await Task.sleep(for: .milliseconds(50)) } catch { throw .stillRunning(last.name) }
            }
        }
        game = nil
    }

    /// Opens an app.
    ///
    /// - Parameters:
    ///   - program: The app.
    ///   - arguments: Its words.
    /// - Returns: The running app.
    /// - Throws: ``GameLaunchError``.
    private static func openApp(
        _ program: GameProgram, arguments: [String]
    ) async throws(GameLaunchError) -> any RunningGame {
        let identifier = Bundle(url: program.url)?.bundleIdentifier
        let isInTheWay = NSWorkspace.shared.runningApplications.contains {
            identifier != nil && $0.bundleIdentifier == identifier && !$0.isTerminated
        }
        guard !isInTheWay else { throw .inTheWay(program.name) }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = arguments
        // An app that is running already would only come to the front, without the words.
        configuration.createsNewApplicationInstance = true
        configuration.addsToRecentItems = false
        do {
            let app = try await NSWorkspace.shared.openApplication(at: program.url, configuration: configuration)
            return RunningApp(name: program.name, app: app)
        } catch {
            throw .refused(program.name, reason: error.localizedDescription)
        }
    }
}

/// A game that the editor started.
@MainActor
public protocol RunningGame {
    /// The game's name, for messages.
    var name: String { get }

    /// Whether it hasn't ended yet.
    var isRunning: Bool { get }

    /// Asks it to quit, as the mapper would.
    func quit() async
}

/// An app that the editor started.
private struct RunningApp: RunningGame {
    let name: String

    /// The app.
    let app: NSRunningApplication

    var isRunning: Bool { !app.isTerminated }

    func quit() async { app.terminate() }
}
