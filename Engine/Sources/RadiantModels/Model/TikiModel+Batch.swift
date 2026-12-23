// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/fakkcompat/fc_commands.cpp` `TikiDump_f`, which loads and describes models one
// after another; here they load at once and are gathered in the order asked
import RadiantFoundation

extension TikiModel {
    /// Loads many models at once, each in a child task, and returns them in the order of their names.
    ///
    /// Each model depends only on its name and the files, so the results equal loading them one after another,
    /// which `isParallel` off does on the caller.
    ///
    /// ```swift
    /// let models = await TikiModel.loadAll(named: names) { files.contents(of: $0) }
    /// ```
    ///
    /// - Parameters:
    ///   - names: The models' game paths.
    ///   - isParallel: Whether to load the models at once or one after another.
    ///   - reader: Returns a file's contents by game path, or `nil`; called from any task.
    /// - Returns: One entry per name: the model, or `nil` where ``init(named:reader:log:)`` gives none.
    public static func loadAll(
        named names: [String], isParallel: Bool = true, reader: @escaping @Sendable (String) -> [UInt8]?
    ) async -> [TikiModel?] {
        await ParallelStage.map(names, isParallel: isParallel) { TikiModel(named: $0, reader: reader) }
    }

    /// Returns the lines the reference's `tikidump` prints after `tiki ` for models named in its order, loading
    /// and describing them at once and joining the text in the order of the names.
    ///
    /// - Parameters:
    ///   - names: The models' game paths, in the order to print them (`tikidump` sorts them with `Q_stricmp`).
    ///   - isParallel: Whether to describe the models at once or one after another.
    ///   - reader: Returns a file's contents by game path, or `nil`; called from any task.
    /// - Returns: The lines, and the names that aren't TIKI models, which `tikidump` reports instead.
    public static func dump(
        named names: [String], isParallel: Bool = true, reader: @escaping @Sendable (String) -> [UInt8]?
    ) async -> (lines: [String], refused: [String]) {
        let described = await ParallelStage.map(names, isParallel: isParallel) {
            TikiModel(named: $0, reader: reader)?.describe()
        }
        var lines: [String] = []
        var refused: [String] = []
        for (name, text) in zip(names, described) {
            if let text { lines += text } else { refused.append(name) }
        }
        return (lines, refused)
    }
}
