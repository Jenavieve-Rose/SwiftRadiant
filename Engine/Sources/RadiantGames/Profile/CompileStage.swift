// SPDX-License-Identifier: GPL-2.0-or-later

/// One step of compiling a map, with the options it takes.
///
/// ```swift
/// for stage in profile.stages { Section(stage.title) { OptionList(stage.options) } }
/// ```
public struct CompileStage: Equatable, Sendable {
    /// What a stage works out.
    public enum Kind: String, Hashable, Sendable {
        /// The tree, the surfaces and the entities.
        case geometry

        /// Which parts of the map can see each other.
        case visibility

        /// Light on surfaces and characters.
        case light

        /// The areas bots find their way by.
        case botAreas
    }

    /// What the stage works out.
    public let kind: Kind

    /// The options, in the order they are shown.
    public let options: [CompileOption]

    /// The options of a quick compile, which saves the most time and still shows the map lit.
    public let quick: StageSettings

    /// The stage's name.
    public var title: String {
        switch kind {
        case .geometry: "Geometry"
        case .visibility: "Visibility"
        case .light: "Light"
        case .botAreas: "Bot areas"
        }
    }

    /// Creates a stage.
    ///
    /// - Parameters:
    ///   - kind: What the stage works out.
    ///   - options: The options, in the order they are shown.
    ///   - quick: The switches of a quick compile.
    init(_ kind: Kind, _ options: [CompileOption], quick: [String] = []) {
        self.kind = kind
        self.options = options
        var settings = StageSettings()
        for flag in quick { settings[flag] = .on }
        self.quick = settings
    }
}

/// One option of a compile stage.
///
/// ```swift
/// if case .number(let number) = option.kind { Slider(value: $value, in: number.range) }
/// ```
public struct CompileOption: Equatable, Identifiable, Sendable {
    /// A number an option takes.
    public struct Number: Equatable, Sendable {
        /// The value the compiler uses when it is told nothing.
        public let standard: Double

        /// The values that are allowed.
        public let range: ClosedRange<Double>
    }

    /// What an option takes.
    public enum Kind: Equatable, Sendable {
        /// Nothing: the option is off unless it is given.
        case toggle

        /// A number.
        case number(Number)
    }

    /// The switch, as the original tool spells it.
    public let flag: String

    /// The option's name in the editor.
    public let title: String

    /// What the option does, in a sentence or two.
    public let help: String

    /// What the option takes.
    public let kind: Kind

    /// The switch, which no other option of its stage has.
    public var id: String { flag }

    /// Creates an option that is on or off.
    ///
    /// - Parameters:
    ///   - flag: The switch, as the original tool spells it.
    ///   - title: The option's name in the editor.
    ///   - help: What the option does.
    /// - Returns: The option.
    static func toggle(_ flag: String, _ title: String, _ help: String) -> CompileOption {
        CompileOption(flag: flag, title: title, help: help, kind: .toggle)
    }

    /// Creates an option that takes a number.
    ///
    /// - Parameters:
    ///   - flag: The switch, as the original tool spells it.
    ///   - title: The option's name in the editor.
    ///   - standard: The value the compiler uses when it is told nothing.
    ///   - range: The values that are allowed.
    ///   - help: What the option does.
    /// - Returns: The option.
    static func number(
        _ flag: String, _ title: String, _ standard: Double, in range: ClosedRange<Double>, _ help: String
    ) -> CompileOption {
        CompileOption(flag: flag, title: title, help: help, kind: .number(Number(standard: standard, range: range)))
    }
}
