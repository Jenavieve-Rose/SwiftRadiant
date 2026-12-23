// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantFileSystem

/// The retail data mounts as the reference mounts it.
///
/// The rows are the mounted paks and their sizes, the `path` listing, and where `which` finds every file in the
/// mounted paks, condensed in `Fixtures/retail-mount-windows.txt` as the reference printed them.
@Suite("Retail mount", .tags(.retailData))
struct RetailMountTests {
    @Test("Every file in the retail archives is found where the reference finds it", RetailData.enabled)
    func mountsAsTheReferenceDoes() throws {
        let fakk = try #require(RetailData.directory).resolvingSymlinksInPath()
        guard RetailData.release == .windows else { return }
        let base = fakk.deletingLastPathComponent()
        let fixture = try TraceFixture(named: "retail-mount-windows.txt")
        let workspace = try TemporaryWorkspace()
        let home = workspace.root.resolvingSymlinksInPath()
        let files = try GameFiles(folders: GameFolders(roots: [base, home], games: ["fakk"]))

        let shown = { (text: String) in
            text.replacing(base.consolePath, with: "<base>").replacing(home.consolePath, with: "<home>")
        }
        let listing = files.searchPathText.split(separator: "\n").map(String.init).filter {
            !$0.hasPrefix("Current search path")
        }
        let sections = [
            "paks": try Self.sizes(of: files.searchPath.archives, below: base), "path": listing.map(shown),
            "which": Self.fileNames(in: files.archives).map { String(shown(files.whichText(for: $0)).dropLast()) },
        ]
        for (name, rows) in sections { #expect(fixture.mismatches(in: name, rows: rows) == [], "\(name)") }
    }

    /// Returns each mounted pak's path below the data folder and its size, sorted.
    ///
    /// - Parameters:
    ///   - paks: The mounted paks.
    ///   - base: The data folder.
    /// - Returns: A row for each pak.
    /// - Throws: The file system's error when a pak's size can't be read.
    static func sizes(of paks: [GameArchive], below base: URL) throws -> [String] {
        try paks.map { pak in
            let relative = String(pak.consolePath.dropFirst(base.consolePath.count + 1))
            let size = try FileManager.default.attributesOfItem(atPath: pak.consolePath.diskText)[.size] ?? 0
            return "\(relative) \(size)"
        }
        .sorted()
    }

    /// Returns every file name in the paks once, in lower case and sorted, as the capture asked about them.
    ///
    /// Names with a quote or a semicolon are left out: a console line can't carry them.
    ///
    /// - Parameter paks: The paks.
    /// - Returns: The names.
    static func fileNames(in paks: [ZipArchive]) -> [String] {
        let names = Set(paks.flatMap(\.entries).map(\.name).filter { !$0.hasSuffix("/") }.map(\.lowercasedASCII))
        return names.filter { !$0.contains("\"") && !$0.contains(";") }
            .sorted { $0.gameBytes.lexicographicallyPrecedes($1.gameBytes) }
    }
}
