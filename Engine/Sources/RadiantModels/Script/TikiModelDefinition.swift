// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `tiki.h` `TikiModel`, `TikiSurface`, `TikiAnim`, `TikiCommand`, `TikiProblem`
public import RadiantFoundation

/// The frame numbers that have a special meaning in an animation's frame commands (`tiki_shared.h`).
///
/// A command's frame is one of these or the number of a frame from 0.
public enum TikiFrame {
    /// The last frame, written `last`.
    public static let last = -5

    /// The end of the animation, written `end`.
    public static let end = -4

    /// The moment the animation is entered, written `entry` or `enter`.
    public static let entry = -3

    /// The moment the animation is left, written `exit`.
    public static let exit = -2

    /// Every frame, written `every`.
    public static let every = -1

    /// The first frame, written `start` or `first`.
    ///
    /// Commands in `init` blocks and lines without a frame number
    /// run here too.
    public static let first = 0
}

/// One command of an `init` block or of an animation's server or client commands.
///
/// ```swift
/// let command = TikiCommand(frame: TikiFrame.entry, arguments: ["sound", "sound/a.wav"], line: 12)
/// ```
public struct TikiCommand: Equatable, Sendable {
    /// The frame it runs on: a frame number or one of the ``TikiFrame`` values.
    public var frame: Int

    /// The command's words.
    ///
    /// The first is the command.
    public var arguments: [String]

    /// The line in its file, from 1.
    public var line: Int

    /// A Boolean value that indicates whether the line of an animation's block had no frame.
    ///
    /// The reference's parser keeps the line's first word as the command and runs it at frame 0, with a
    /// warning. Ritual's loader read that word as the frame (`atoi` gives 0) and the rest as the command, which
    /// is what its caches hold.
    public var isUnframed: Bool

    /// Creates a command.
    ///
    /// - Parameters:
    ///   - frame: The frame it runs on.
    ///   - arguments: The command's words, the command first.
    ///   - line: The line in its file.
    ///   - isUnframed: Whether the line had no frame.
    public init(
        frame: Int = TikiFrame.first, arguments: [String] = [], line: Int = 0, isUnframed: Bool = false
    ) {
        self.frame = frame
        self.arguments = arguments
        self.line = line
        self.isUnframed = isUnframed
    }
}

/// The flags of a surface line (`MDL_SURFACE_*`, `qfiles.h`).
public struct TikiSurfaceFlags: OptionSet, Sendable {
    /// The flags' bits.
    public let rawValue: Int32

    /// Creates flags from bits.
    ///
    /// - Parameter rawValue: The bits.
    public init(rawValue: Int32) { self.rawValue = rawValue }

    /// The first skin (`skin1`).
    public static let skin1 = TikiSurfaceFlags(rawValue: 1 << 0)

    /// The second skin (`skin2`).
    public static let skin2 = TikiSurfaceFlags(rawValue: 1 << 1)

    /// The surface isn't drawn (`nodraw`, `+nodraw`).
    public static let noDraw = TikiSurfaceFlags(rawValue: 1 << 2)

    /// The surface cross-fades between skins (`crossfade`).
    public static let crossfade = TikiSurfaceFlags(rawValue: 1 << 6)

    /// The surface takes no damage skin (`nodamage`).
    public static let noDamage = TikiSurfaceFlags(rawValue: 1 << 7)

    /// The surface's textures have no mipmaps (`nomipmaps`).
    public static let noMipmaps = TikiSurfaceFlags(rawValue: 1 << 8)

    /// The surface's textures ignore the picture-size setting (`nopicmip`).
    public static let noPicmip = TikiSurfaceFlags(rawValue: 1 << 9)
}

/// The flags of an animation line (`MDL_ANIM_*` and the parser's own).
public struct TikiAnimationFlags: OptionSet, Sendable {
    /// The flags' bits.
    public let rawValue: Int32

    /// Creates flags from bits.
    ///
    /// - Parameter rawValue: The bits.
    public init(rawValue: Int32) { self.rawValue = rawValue }

    /// The animation moves the entity (`deltadriven`).
    public static let deltaDriven = TikiAnimationFlags(rawValue: 1 << 0)

    /// The animation keeps the entity's angles (`default_angles`).
    public static let defaultAngles = TikiAnimationFlags(rawValue: 1 << 3)

    /// The animation is exempt from the time check (`notimecheck`).
    public static let noTimeCheck = TikiAnimationFlags(rawValue: 1 << 4)

    /// The animation doesn't repeat.
    ///
    /// Ritual's keyword is spelt `dontrepeate`.
    public static let dontRepeat = TikiAnimationFlags(rawValue: 1 << 5)

    /// The animation is chosen at random among those of its alias (`random`).
    public static let random = TikiAnimationFlags(rawValue: 1 << 6)
}

/// One `surface` line, or the lines of one name merged.
///
/// ```swift
/// let all = definition.surfaces.first { $0.name == "all" }
/// ```
public struct TikiSurfaceDefinition: Equatable, Sendable {
    /// The name the lines give. `all` applies to every surface, and `*` after the first character matches any
    /// ending.
    public var name: String

    /// One entry for each skin.
    ///
    /// A name with a `.` is a texture path, resolved against `path`.
    public var shaders: [String] = []

    /// The `path` that was in force when each shader was named, in step with ``shaders``.
    ///
    /// It is empty for a shader named before any `path` line. Ritual's loader resolved such a texture against
    /// the directory of the `.tik` file, which the reference's parser doesn't.
    public var shaderDirectories: [String] = []

    /// The flags set.
    public var setFlags: TikiSurfaceFlags = []

    /// The flags cleared (`-nodraw`).
    public var clearFlags: TikiSurfaceFlags = []

    /// The damage multiplier (`damage`).
    public var damage: Float = 1

    /// Creates a surface with no shaders or flags.
    ///
    /// - Parameter name: The surface's name.
    public init(name: String) { self.name = name }
}

/// One line of the `animations` block, with its frame commands.
///
/// ```swift
/// let idle = definition.animations[0]  // alias "idle", file "models/x/idle.ska"
/// ```
public struct TikiAnimationDefinition: Equatable, Sendable {
    /// The name the game plays the animation by.
    public var alias: String

    /// The animation's file, resolved against `path`.
    public var file: String

    /// The flags of the line.
    public var flags: TikiAnimationFlags = []

    /// The weight among animations of one alias (`weight`).
    public var weight: Float = 1

    /// The cross-blend time in milliseconds (`crossblend`), or -1 for the default.
    public var crossBlend = -1

    /// The commands the server runs.
    public var server: [TikiCommand] = []

    /// The commands the client runs.
    public var client: [TikiCommand] = []

    /// Creates an animation with no flags or commands.
    ///
    /// - Parameters:
    ///   - alias: The animation's name.
    ///   - file: The animation's file.
    public init(alias: String, file: String) {
        self.alias = alias
        self.file = file
    }
}

/// A place in a TIKI file that the parser read past: an unknown keyword, or structure it tolerated.
public struct TikiProblem: Equatable, Sendable {
    /// The file the line is in, which may be an included file.
    public let file: String

    /// The line, from 1.
    public let line: Int

    /// What was found.
    public let message: String

    /// Creates a problem.
    ///
    /// - Parameters:
    ///   - file: The file.
    ///   - line: The line, from 1.
    ///   - message: What was found.
    public init(file: String, line: Int, message: String) {
        self.file = file
        self.line = line
        self.message = message
    }
}

/// What a `.tik` file and everything it includes define: setup, init commands and animations.
///
/// ``TikiScript/parse(_:file:reader:)`` makes one.
///
/// ```swift
/// let definition = try TikiScript.parse(bytes, file: "models/obj_toilet.tik") { reader($0) }
/// print(definition.animations.map(\.alias))
/// ```
public struct TikiModelDefinition: Equatable, Sendable {
    /// The `.tik` file's game path.
    public var name: String

    /// The model's scale (`scale`).
    public var scale: Float = 1

    /// The level-of-detail scale (`lod_scale`).
    public var lodScale: Float = 1

    /// A Boolean value that indicates whether the text has a `lod_scale` line.
    ///
    /// Ritual's caches hold a text value multiplied by 0.2 and an absent one as 1.
    public var hasLodScale = false

    /// The level-of-detail bias (`lod_bias`).
    public var lodBias: Float = 0

    /// The radius the text sets (`radius`), or 0 when it leaves it to the model's bounds.
    public var radius: Float = 0

    /// The offset of the model's origin (`origin`).
    public var origin = Vector3(0, 0, 0)

    /// The offset of the light sample point (`lightoffset`).
    public var lightOffset = Vector3(0, 0, 0)

    /// The directory the file names are resolved against: the last `path` of the file or its includes.
    public var path = ""

    /// The skeletal model's file, resolved against `path`, or empty for a vertex-animated model.
    public var skeletonModel = ""

    /// The `surface` lines, one for each name.
    public var surfaces: [TikiSurfaceDefinition] = []

    /// The `init` commands for the server.
    public var initServer: [TikiCommand] = []

    /// The `init` commands for the client.
    public var initClient: [TikiCommand] = []

    /// The animations, in file order.
    public var animations: [TikiAnimationDefinition] = []

    /// Every file `$include` pulled in.
    public var includes: [String] = []

    /// The unknown keywords, flags and frame specifiers.
    public var unknown: [TikiProblem] = []

    /// Structure the retail parser tolerated, such as a block closed by the end of the file.
    public var warnings: [TikiProblem] = []

    /// Creates an empty definition.
    ///
    /// - Parameter name: The `.tik` file's game path.
    public init(name: String) { self.name = name }
}
