// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `FS_Path_f` and `FS_Which_f`, in the reference's `files.cpp`
import RadiantFoundation

@testable import RadiantFileSystem

/// The search path in the words of the reference's `path` and `which` commands, which the fixtures hold.
extension GameFiles {
    /// The places to look, in order, as `path` prints them.
    var searchPathText: String {
        let places = searchPath.places.map { place in
            switch place {
            case .archive(let archive):
                let count = archive.zip.entries.count { !$0.name.isEmpty && !$0.name.hasSuffix("/") }
                return "\(archive.consolePath) (\(count) files)\n"
            case .folder(let folder): return "\(folder.consolePath)\n"
            }
        }
        return "Current search path:\n" + places.joined() + "\n"
    }

    /// Where a file is found, as `which` prints it.
    ///
    /// - Parameter name: The file's path. One leading slash or backslash is dropped.
    /// - Returns: The line, with its line break.
    func whichText(for name: String) -> String {
        let shown = name.hasPrefix("/") || name.hasPrefix("\\") ? String(name.dropFirst()) : name
        guard let path = GameFilePath(name) else { return "File not found: \"\(shown)\"\n" }
        for place in searchPath.places {
            switch place {
            case .archive(let archive) where archive.entry(for: path) != nil:
                return "File \"\(shown)\" found in \"\(archive.consolePath)\"\n"
            case .folder(let folder) where folder.url(of: path).isFile:
                return "File \"\(shown)\" found at \"\(folder.consolePath)\"\n"
            default: continue
            }
        }
        return "File not found: \"\(shown)\"\n"
    }
}
