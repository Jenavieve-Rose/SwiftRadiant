// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
public import RadiantFoundation

/// The entity descriptions that come with SwiftRadiant.
///
/// Those for id's games are the comments in id's own game code; `Reference/entities.py` writes them. The one for
/// F.A.K.K.² is SwiftRadiant's own, for the classes that the game's TIKI files don't describe.
///
/// ```swift
/// let file = try BundledEntities.file(named: "quake2")
/// ```
public enum BundledEntities {
    /// Reads one of the files.
    ///
    /// - Parameter name: The file's name without its extension.
    /// - Returns: What the file describes.
    /// - Throws: ``MalformedDataError`` when no such file comes with SwiftRadiant.
    public static func file(named name: String) throws(MalformedDataError) -> EntityFile {
        let file = "\(name).def"
        guard let folder = Bundle.module.resourceURL,
            let contents = try? Data(contentsOf: folder.appending(path: "Resources/\(file)"))
        else { throw MalformedDataError(file: file, offset: 0, reason: "it doesn't come with SwiftRadiant") }
        return QuakedReader.read(Array(contents), file: file)
    }
}
