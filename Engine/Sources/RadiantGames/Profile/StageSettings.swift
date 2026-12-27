// SPDX-License-Identifier: GPL-2.0-or-later

/// What a mapper chose for the options of a compile stage.
///
/// It holds only choices that were made; every other option keeps the compiler's own default. So settings saved for
/// one version of a profile still fit the next.
///
/// ```swift
/// var settings = StageSettings()
/// settings["-bounce"] = .number(4)
/// let words = settings.arguments(for: lightStage)  // ["-bounce", "4"]
/// ```
public struct StageSettings: Codable, Equatable, Sendable {
    /// A choice for one option.
    public enum Value: Codable, Equatable, Sendable {
        /// The option is given.
        case on

        /// The option is given with a number.
        case number(Double)
    }

    /// The choices, by the option's switch.
    private var values: [String: Value] = [:]

    /// Creates settings that leave every option at its default.
    public init() {}

    /// Accesses the choice for an option.
    ///
    /// - Parameter flag: The option's switch.
    /// - Returns: The choice, or `nil` when the option is left at its default.
    public subscript(flag: String) -> Value? {
        get { values[flag] }
        set { values[flag] = newValue }
    }

    /// Returns the words that tell the original tool these choices.
    ///
    /// A choice equal to the default is left out, as is one for a switch the stage doesn't have. A number outside
    /// the option's range is brought inside it.
    ///
    /// - Parameter stage: The stage the settings are for.
    /// - Returns: The switches and their values, in the order of the stage's options.
    public func arguments(for stage: CompileStage) -> [String] {
        stage.options.flatMap { option -> [String] in
            switch (option.kind, values[option.flag]) {
            case (.toggle, .on): return [option.flag]
            case (.number(let number), .number(let value)):
                let allowed = min(max(value, number.range.lowerBound), number.range.upperBound)
                return allowed == number.standard ? [] : [option.flag, Self.text(allowed)]
            default: return []
            }
        }
    }

    /// Returns a number without a needless fraction.
    ///
    /// - Parameter value: The number.
    /// - Returns: `128` for 128, and `0.5` for a half.
    private static func text(_ value: Double) -> String {
        Int(exactly: value).map { String($0) } ?? String(value)
    }
}
