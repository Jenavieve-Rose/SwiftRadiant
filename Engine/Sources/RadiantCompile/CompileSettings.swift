// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantGames

/// How a mapper wants a map compiled.
///
/// ```swift
/// var settings = CompileSettings()
/// settings.choice = .quick
/// let words = settings.words(for: profile)  // ["-fastvis", "-noextra"]
/// ```
public struct CompileSettings: Codable, Equatable, Sendable {
    /// A set of options with a name.
    public enum Choice: String, CaseIterable, Codable, Sendable {
        /// The options that save the most time and still show the map lit.
        case quick

        /// What the original compiler does when it's told nothing.
        case final

        /// The mapper's own options.
        case custom
    }

    /// The set in use.
    public var choice = Choice.final

    /// The mapper's own options, by the stage's name.
    private var custom: [String: StageSettings] = [:]

    /// Creates settings for a final compile.
    public init() {}

    /// Returns the options of a stage.
    ///
    /// - Parameter stage: The stage.
    /// - Returns: The options that aren't at the compiler's default.
    public func settings(for stage: CompileStage) -> StageSettings {
        switch choice {
        case .quick: stage.quick
        case .final: StageSettings()
        case .custom: custom[stage.kind.rawValue] ?? StageSettings()
        }
    }

    /// Returns the words that tell the original tools these choices.
    ///
    /// - Parameter profile: The game.
    /// - Returns: The switches and their values, in the order of the stages and their options.
    public func words(for profile: GameProfile) -> [String] {
        profile.stages.flatMap { settings(for: $0).arguments(for: $0) }
    }

    /// Returns the choice for an option.
    ///
    /// - Parameters:
    ///   - flag: The option's switch.
    ///   - kind: Its stage.
    ///   - profile: The game.
    /// - Returns: The choice, or `nil` when the option is at the compiler's default.
    public func value(for flag: String, of kind: CompileStage.Kind, in profile: GameProfile) -> StageSettings.Value? {
        profile.stages.first { $0.kind == kind }.flatMap { settings(for: $0)[flag] }
    }

    /// Changes an option, which makes the options the mapper's own, starting from the set that was in use.
    ///
    /// - Parameters:
    ///   - value: The choice, or `nil` for the compiler's default.
    ///   - flag: The option's switch.
    ///   - kind: Its stage.
    ///   - profile: The game.
    public mutating func set(
        _ value: StageSettings.Value?, for flag: String, of kind: CompileStage.Kind, in profile: GameProfile
    ) {
        if choice != .custom {
            custom = Dictionary(
                uniqueKeysWithValues: profile.stages.map { ($0.kind.rawValue, settings(for: $0)) })
            choice = .custom
        }
        custom[kind.rawValue, default: StageSettings()][flag] = value
    }
}
