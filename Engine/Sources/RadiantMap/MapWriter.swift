// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the `.map` layout Ritual's editor saves, as the map sources of Ritual's tools have it (no source)

/// Writes a ``MapDocument`` as `.map` text in the layout Ritual's editor saves.
///
/// Reading the text back gives an equal document; numbers are written in their shortest form that reads back
/// the same, so the text can differ from the editor's in spacing and digits only.
///
/// ```swift
/// let text = MapWriter.text(of: document)
/// let again = try MapDocument(bytes: Array(text.utf8), file: "again.map")  // again == document
/// ```
public enum MapWriter {
    /// Returns a document's text.
    ///
    /// - Parameter document: The document.
    /// - Returns: The text, with Ritual's `// brush n` comments, numbered per entity.
    public static func text(of document: MapDocument) -> String {
        var lines: [String] = []
        for (index, entity) in document.entities.enumerated() {
            lines.append("// entity \(index)")
            lines.append("{")
            for pair in entity.pairs { lines.append("\"\(pair.key)\" \"\(pair.value)\"") }
            for (number, primitive) in entity.primitives.enumerated() {
                switch primitive {
                case .brush(let brush): lines += brushLines(brush, number: number)
                case .patch(let patch): lines += patchLines(patch, number: number)
                }
            }
            lines.append("}")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Returns a brush's lines.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - number: The brush's place among its entity's primitives.
    /// - Returns: The comment, the braces and one line per side.
    static func brushLines(_ brush: MapBrush, number: Int) -> [String] {
        var lines = ["// brush \(number)", "{"]
        for side in brush.sides {
            let points = side.points.map { "( \(numbers([$0.x, $0.y, $0.z])) )" }.joined(separator: " ")
            let projection = side.projection
            var words = [
                points, side.texture,
                numbers([projection.shift.x, projection.shift.y, projection.rotation]),
                numbers([projection.scale.x, projection.scale.y]),
            ]
            if let flags = side.flags { words.append(flagText(flags)) }
            words += side.settings.map(settingText)
            lines.append(words.joined(separator: " "))
        }
        lines.append("}")
        return lines
    }

    /// Returns a patch's lines.
    ///
    /// - Parameters:
    ///   - patch: The patch.
    ///   - number: The patch's place among its entity's primitives.
    /// - Returns: The comment, `patchDef2`, the header and one line per column of control points.
    static func patchLines(_ patch: MapPatch, number: Int) -> [String] {
        let header = ["(", "\(patch.width) \(patch.height)", flagText(patch.flags)] + patch.settings.map(settingText)
        var lines = ["// brush \(number)", "{", " patchDef2", " {", "  \(patch.texture)"]
        lines.append("  " + (header + [")"]).joined(separator: " "))
        lines.append("(")
        for column in patch.columns {
            let points = column.map { vertex in
                let position = vertex.position
                let coordinate = vertex.textureCoordinate
                return "( \(numbers([position.x, position.y, position.z, coordinate.x, coordinate.y])) )"
            }
            lines.append("( " + points.joined(separator: " ") + " )")
        }
        lines += [")", " }", "}"]
        return lines
    }

    /// Returns numbers separated by spaces.
    ///
    /// - Parameter values: The numbers.
    /// - Returns: Each in its shortest form.
    private static func numbers(_ values: [Double]) -> String {
        values.map(MapNumber.text).joined(separator: " ")
    }

    /// Returns the contents, surface flags and value separated by spaces.
    ///
    /// - Parameter flags: The three numbers.
    /// - Returns: Their text.
    private static func flagText(_ flags: MapSurfaceFlags) -> String {
        "\(flags.contents) \(flags.surfaceFlags) \(flags.value)"
    }

    /// Returns a setting's keyword and arguments separated by spaces.
    ///
    /// - Parameter setting: The setting.
    /// - Returns: Its text.
    private static func settingText(_ setting: MapSurfaceSetting) -> String {
        ([setting.keyword] + setting.arguments).joined(separator: " ")
    }
}
