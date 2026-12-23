// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantFileSystem

/// The search path over synthetic layouts equals the reference's.
///
/// `Fixtures/precedence.json` holds layouts of paks, `.pk3dir` folders, language paks, loose files, a mod and
/// the home folder, with what the reference's `path` and `which` printed for each.
@Suite("Precedence")
struct PrecedenceTests {
    /// One layout from the fixture.
    struct Scenario: Decodable, CustomTestStringConvertible {
        /// The layout's name.
        let name: String

        /// The variables set on the command line, as name and value.
        let set: [[String]]

        /// Each file to make below the layout's folder: a list of names makes a pak, `nil` a loose file.
        let files: [String: [String]?]

        /// The names `which` was asked about.
        let which: [String]

        /// What the reference printed.
        let output: [String]

        var testDescription: String { name }
    }

    /// The fixture's layouts.
    struct Layouts: Decodable {
        /// The layouts in order.
        let scenarios: [Scenario]
    }

    /// The fixture's layouts, read once.
    static let scenarios: [Scenario] = {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/precedence.json")
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode(Layouts.self, from: data).scenarios) ?? []
    }()

    @Test("The fixture has the six layouts")
    func readsTheFixture() {
        #expect(Self.scenarios.map(\.name) == ["installed", "disc", "disc-language", "missing-language", "mac", "mod"])
    }

    @Test("The search path and which equal the reference's", arguments: scenarios)
    func searchesInTheReferenceOrder(_ scenario: Scenario) throws {
        let workspace = try TemporaryWorkspace()
        let root = workspace.root.resolvingSymlinksInPath()
        try Self.build(scenario.files, in: root)
        let base = root.appending(path: "base", directoryHint: .isDirectory)
        let home = root.appending(path: "home", directoryHint: .isDirectory)
        let settings = Dictionary(scenario.set.map { ($0[0], $0[1]) }) { _, last in last }
        let mods = ["fs_basegame", "fs_game"].compactMap { settings[$0] }.filter { $0 != "" && $0 != "fakk" }
        let folders = GameFolders(roots: [base, home], games: ["fakk"] + mods, language: settings["fs_language"] ?? "")
        let files = try GameFiles(folders: folders)

        let printed = files.searchPathText + scenario.which.map { files.whichText(for: $0) }.joined()
        let lines = printed.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map { line in
            String(line).replacing(base.consolePath, with: "<base>").replacing(home.consolePath, with: "<home>")
        }
        #expect(lines == scenario.output)
    }

    /// Makes a layout's files: paks whose entries hold their own names, and loose files.
    ///
    /// - Parameters:
    ///   - files: Each file's path below `root`, with the names in it for a pak or `nil` for a loose file.
    ///   - root: The layout's folder.
    /// - Throws: The file system's error when a file can't be written.
    static func build(_ files: [String: [String]?], in root: URL) throws {
        for (relative, names) in files {
            let url = root.appending(path: relative)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard let names else {
                try Data("\(relative)\n".utf8).write(to: url)
                continue
            }
            var pak = ZipBuilder()
            for name in names { pak.add(name, "\(relative):\(name)\n") }
            try pak.data.write(to: url)
        }
    }
}
