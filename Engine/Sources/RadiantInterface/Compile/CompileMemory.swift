// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantCompile

/// What the app remembers about compiling: each map's settings, and the files it wrote into the games' folders.
///
/// ```swift
/// memory[settingsOf: file].choice = .quick
/// ```
@MainActor
final class CompileMemory {
    /// Where each map's settings are kept.
    private static let settingsKey = "CompileSettings"

    /// Where the record of written files is kept.
    private static let writtenKey = "WrittenMaps"

    /// Where everything is kept.
    private let defaults: UserDefaults

    /// Creates the memory.
    ///
    /// - Parameter defaults: Where everything is kept.
    init(defaults: UserDefaults) { self.defaults = defaults }

    /// The settings of a map, which are those of a final compile at first.
    ///
    /// - Parameter map: The map's file.
    subscript(settingsOf map: URL) -> CompileSettings {
        get { read(from: allSettings[Self.path(of: map)]) ?? CompileSettings() }
        set {
            var all = allSettings
            all[Self.path(of: map)] = newValue == CompileSettings() ? nil : try? JSONEncoder().encode(newValue)
            defaults.set(all, forKey: Self.settingsKey)
        }
    }

    /// The files the app wrote.
    var written: WrittenMaps {
        get { read(from: defaults.data(forKey: Self.writtenKey)) ?? WrittenMaps() }
        set { if let data = try? JSONEncoder().encode(newValue) { defaults.set(data, forKey: Self.writtenKey) } }
    }

    /// Every map's settings, by its path.
    private var allSettings: [String: Data] { defaults.dictionary(forKey: Self.settingsKey) as? [String: Data] ?? [:] }

    /// Reads something that was kept.
    ///
    /// - Parameter data: The bytes, or `nil`.
    /// - Returns: The value, or `nil` when there is none that can be read.
    private func read<Value: Decodable>(from data: Data?) -> Value? {
        data.flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    /// Returns a file's path with links resolved, so that a map is remembered once.
    ///
    /// - Parameter url: The file.
    /// - Returns: The path.
    private static func path(of url: URL) -> String {
        url.resolvingSymlinksInPath().path(percentEncoded: false)
    }
}
