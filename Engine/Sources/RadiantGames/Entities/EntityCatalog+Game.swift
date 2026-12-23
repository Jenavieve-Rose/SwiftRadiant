// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantEntities
public import RadiantFileSystem
public import RadiantFoundation

extension EntityCatalog {
    /// Creates the catalogue of an open game.
    ///
    /// ```swift
    /// let catalog = try EntityCatalog(profile: profile, addOn: nil, files: files)
    /// ```
    ///
    /// - Parameters:
    ///   - profile: The game's profile.
    ///   - addOn: The mission pack or mod that is open, whose descriptions come before the base game's, or `nil`.
    ///   - files: The game's files.
    /// - Throws: ``MalformedDataError`` when a file that comes with SwiftRadiant is missing. What is wrong in the
    ///   game's own files is in ``EntityCatalog/problems``.
    public init(profile: GameProfile, addOn: AddOn?, files: GameFiles) throws(MalformedDataError) {
        var sources: [EntityFile] = []
        for source in (addOn?.entities ?? []) + profile.entities {
            switch source {
            case .bundled(let name): sources.append(try BundledEntities.file(named: name))
            case .tikiFiles: sources += Self.tikiFiles(in: files)
            }
        }
        self.init(sources)
    }

    /// Reads the descriptions in a game's TIKI files.
    ///
    /// - Parameter files: The game's files.
    /// - Returns: What each file describes, in the order of their paths.
    private static func tikiFiles(in files: GameFiles) -> [EntityFile] {
        let paths = files.records(endingIn: [".tik"]).map(\.path)
        return ParallelStage.mapNow(paths, isParallel: true) { path in
            do {
                return QuakedReader.read(try files.contents(of: path) ?? [], file: path)
            } catch {
                return EntityFile(problems: [EntityProblem(file: path, line: 1, message: "\(error)")])
            }
        }
    }
}
