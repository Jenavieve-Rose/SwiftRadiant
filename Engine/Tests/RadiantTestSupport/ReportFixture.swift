// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

/// A report the reference printed for the retail data, kept in a `Fixtures` folder.
///
/// Lines starting with `#` are comments. A test builds the same report from the port and compares the two with
/// ``differences(from:)``, which names each line one side has and the other lacks.
public struct ReportFixture: Sendable {
    /// The report's lines, comments left out, in their order in the file.
    public let lines: [String]

    /// Reads a report from the `Fixtures` folder beside the calling test file.
    ///
    /// - Parameters:
    ///   - name: The file name, such as `shader-report.txt`.
    ///   - testFile: The path of the test file. Leave it out.
    /// - Throws: The file system's error when the file can't be read.
    public init(named name: String, besideTestFile testFile: String = #filePath) throws {
        let url = URL(filePath: testFile).deletingLastPathComponent().appending(path: "Fixtures/\(name)")
        let text = try String(contentsOf: url, encoding: .utf8)
        lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            .filter { !$0.hasPrefix("#") }
    }

    /// Returns the lines only the fixture has, marked `-`, then the lines only the port's report has, marked `+`.
    ///
    /// - Parameter report: The port's report lines.
    /// - Returns: The differences; empty when the two hold the same lines.
    public func differences(from report: [String]) -> [String] {
        let expected = Set(lines)
        let actual = Set(report)
        return expected.subtracting(actual).sorted().map { "- \($0)" }
            + actual.subtracting(expected).sorted().map { "+ \($0)" }
    }
}
