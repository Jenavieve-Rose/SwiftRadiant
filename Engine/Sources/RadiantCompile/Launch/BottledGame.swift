// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import Foundation

/// A Windows program in one of CrossOver's bottles that the editor started.
@MainActor
final class BottledGame: RunningGame {
    let name: String

    /// The program's file name, by which Windows ends it.
    private let file: String

    /// The bottle.
    private let bottle: String

    /// CrossOver's starter.
    private let starter: URL

    /// The starter at work, which waits until the program has ended.
    private let process: Process

    /// Starts a program.
    ///
    /// - Parameters:
    ///   - program: The program.
    ///   - bottle: Its bottle.
    ///   - arguments: Its words.
    /// - Throws: ``GameLaunchError``.
    init(_ program: GameProgram, in bottle: String, arguments: [String]) async throws(GameLaunchError) {
        guard let starter = Self.starter(for: program.url) else { throw .noCrossOver }
        guard await !Self.isRunning(program.url) else { throw .inTheWay(program.name) }
        (name, file, self.bottle, self.starter) = (program.name, program.url.lastPathComponent, bottle, starter)
        let words = Self.words(for: program.url, in: bottle, arguments: arguments)
        let log = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: log) }
        do {
            try Data().write(to: log)
            process = try Self.run(starter, words, errors: try FileHandle(forWritingTo: log))
        } catch {
            throw .refused(program.name, reason: error.localizedDescription)
        }
        if let reason = await Self.failure(of: process, program: program.url, log: log) {
            throw .refused(program.name, reason: reason)
        }
    }

    /// Waits until a program runs, for a few seconds at most.
    ///
    /// - Parameters:
    ///   - process: The starter at work.
    ///   - program: The program, by its path on the Mac.
    ///   - log: What the starter says about errors.
    /// - Returns: Why it doesn't run, or `nil` when it does or still may.
    private static func failure(of process: Process, program: URL, log: URL) async -> String? {
        let limit = ContinuousClock.now + .seconds(15)
        while process.isRunning {
            guard .now < limit, await !isRunning(program) else { return nil }
            guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return nil }
        }
        let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        return reason(in: text, status: process.terminationStatus)
    }

    /// Returns why the starter ended before the program ran.
    ///
    /// - Parameters:
    ///   - log: What it said.
    ///   - status: The number it ended with.
    /// - Returns: Its last line, or a sentence with the number when it said nothing.
    nonisolated static func reason(in log: String, status: Int32) -> String {
        let line = log.split(whereSeparator: \.isNewline).last { !$0.allSatisfy(\.isWhitespace) }
        return line.map(String.init) ?? "CrossOver ended at once, with status \(status)."
    }

    var isRunning: Bool { process.isRunning }

    func quit() async {
        // Without its switch for force, this asks the program's windows to close.
        _ = try? Self.run(starter, ["--bottle", bottle, "--no-gui", "taskkill", "/IM", file])
    }

    /// Returns the starter's words.
    ///
    /// - Parameters:
    ///   - program: The program, by its path on the Mac.
    ///   - bottle: Its bottle.
    ///   - arguments: Its words.
    /// - Returns: The words.
    nonisolated static func words(for program: URL, in bottle: String, arguments: [String]) -> [String] {
        let folder = program.deletingLastPathComponent().path(percentEncoded: false)
        return ["--bottle", bottle, "--workdir", folder, program.path(percentEncoded: false)] + arguments
    }

    /// Returns CrossOver's program that starts others.
    ///
    /// There can be several CrossOvers, such as a preview of the next one. One that is newer than a bottle changes the
    /// bottle for good, so this is the one the bottle was made with if that is still there.
    ///
    /// - Parameter program: The program to start, by its path on the Mac.
    /// - Returns: The starter, or `nil` when CrossOver isn't here.
    private static func starter(for program: URL) -> URL? {
        let apps = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: "com.codeweavers.CrossOver")
        let versions = apps.map { Bundle(url: $0)?.infoDictionary?["CFBundleVersion"] as? String ?? "" }
        guard let index = bestVersion(for: bottleVersion(of: program), of: versions) else { return nil }
        let file = apps[index].appending(path: "Contents/SharedSupport/CrossOver/bin/cxstart")
        return FileManager.default.isExecutableFile(atPath: file.path(percentEncoded: false)) ? file : nil
    }

    /// Reads which CrossOver a bottle belongs to.
    ///
    /// - Parameter program: A program in the bottle, by its path on the Mac.
    /// - Returns: The version, or `nil` when the bottle doesn't say.
    nonisolated static func bottleVersion(of program: URL) -> String? {
        let parts = program.pathComponents
        guard let bottles = parts.lastIndex(of: "Bottles"), parts.indices.contains(bottles + 1) else { return nil }
        let bottle = parts[1...(bottles + 1)].reduce(URL(filePath: "/")) { $0.appending(path: $1) }
        let text = try? String(contentsOf: bottle.appending(path: "cxbottle.conf"), encoding: .utf8)
        let line = text?.split(whereSeparator: \.isNewline).first { $0.hasPrefix("\"Version\"") }
        return line?.split(separator: "\"").last.map(String.init)
    }

    /// Chooses the CrossOver that changes a bottle least.
    ///
    /// - Parameters:
    ///   - version: The version the bottle belongs to, or `nil` if that isn't known.
    ///   - versions: The versions on this Mac.
    /// - Returns: The index of the same version, of the next newer one, or of the newest, or `nil` if there is none.
    nonisolated static func bestVersion(for version: String?, of versions: [String]) -> Int? {
        let sorted = versions.indices.sorted {
            versions[$0].compare(versions[$1], options: .numeric) == .orderedAscending
        }
        guard let version else { return sorted.first }
        return sorted.first { versions[$0].compare(version, options: .numeric) != .orderedAscending } ?? sorted.last
    }

    /// Runs a program without waiting for it.
    ///
    /// - Parameters:
    ///   - file: The program.
    ///   - arguments: Its words.
    ///   - errors: Where its messages about errors go.
    /// - Returns: The running program.
    /// - Throws: The system's error.
    private static func run(
        _ file: URL, _ arguments: [String], errors: FileHandle = .nullDevice
    ) throws -> Process {
        let process = Process()
        process.executableURL = file
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        try process.run()
        return process
    }

    /// Returns whether a Windows program runs already.
    ///
    /// - Parameter program: The program, by its path on the Mac.
    /// - Returns: `true` if one of the Mac's processes is it.
    @concurrent
    private nonisolated static func isRunning(_ program: URL) async -> Bool {
        let (process, pipe) = (Process(), Pipe())
        process.executableURL = URL(filePath: "/bin/ps")
        process.arguments = ["-axo", "command="]
        process.standardOutput = pipe
        guard (try? process.run()) != nil, let data = try? pipe.fileHandleForReading.readToEnd() else { return false }
        return isListed(program, in: String(decoding: data, as: UTF8.self))
    }

    /// Returns whether a Windows program is in a list of commands.
    ///
    /// - Parameters:
    ///   - program: The program, by its path on the Mac.
    ///   - commands: The commands, one in each line.
    /// - Returns: `true` if a line begins with its path as Windows writes it.
    nonisolated static func isListed(_ program: URL, in commands: String) -> Bool {
        guard let drive = program.pathComponents.lastIndex(where: { $0.hasPrefix("drive_") }) else { return false }
        let letter = program.pathComponents[drive].dropFirst("drive_".count)
        let path = "\(letter):\\" + program.pathComponents[(drive + 1)...].joined(separator: "\\")
        return commands.split(separator: "\n").contains { line in
            line.drop { $0 == "\"" || $0 == " " }.range(of: path, options: [.anchored, .caseInsensitive]) != nil
        }
    }
}
