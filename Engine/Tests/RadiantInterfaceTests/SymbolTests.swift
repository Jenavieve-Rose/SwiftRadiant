// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import Foundation
import Testing

@testable import RadiantInterface

/// Tests that every symbol the interface names exists, as a name that doesn't leaves a blank button.
@Suite("Symbols")
struct SymbolTests {
    /// Returns the names in the interface's sources that follow one of some labels.
    ///
    /// - Parameter labels: The labels of the arguments.
    /// - Returns: The names.
    /// - Throws: An error when the sources can't be read.
    private func names(after labels: String) throws -> Set<String> {
        let tests = URL(filePath: #filePath).deletingLastPathComponent()
        let sources = tests.appending(path: "../../Sources/RadiantInterface").standardizedFileURL
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        let pattern = try Regex("(?:\(labels)): \"([a-z0-9.]+)\"", as: (Substring, Substring).self)
        var names: Set<String> = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            names.formUnion(text.matches(of: pattern).map { String($0.output.1) })
        }
        return names
    }

    @Test("Apple has every symbol that is asked of it")
    func appleSymbols() throws {
        let names = try names(after: "systemImage|systemName")
        #expect(names.count > 10)
        let missing = names.filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil }
        #expect(missing.isEmpty)
    }

    @Test("The module has every symbol of its own")
    func ownSymbols() throws {
        let names = try names(after: "ownImage")
        #expect(names.isSuperset(of: ["brush.draw", "brush.clip"]))
        let missing = names.filter { Bundle.module.image(forResource: $0) == nil }
        #expect(missing.isEmpty)
    }
}
