// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/formats/include/fakk/tikimodel.h` `LoadedTiki` and `TikiAnimData`, and the
// model kept behind a handle in `engine/fakkcompat/fc_tiki.cpp`
public import RadiantFoundation

/// The frames of one animation: a skeletal animation for a model with a skeleton, otherwise a vertex-animated
/// mesh (`TikiAnimData`).
///
/// ```swift
/// if case .skeletal(let animation) = model.animations[0].frames { print(animation.frameTime) }
/// ```
public enum TikiAnimationFrames: Equatable, Sendable {
    /// An `.ska` file's frames, which pose the model's skeleton.
    case skeletal(SkeletalAnimation)

    /// A `.tan` file: a mesh with its vertices and tags stored in every frame.
    case vertex(TANModel)

    /// The number of frames (`TikiAnimData::numFrames`), at least 1 for a loaded animation.
    public var frameCount: Int {
        switch self {
        case .skeletal(let animation): animation.frames.count
        case .vertex(let model): model.frames.count
        }
    }

    /// The file's total time, in seconds.
    public var totalTime: Float {
        switch self {
        case .skeletal(let animation): animation.totalTime
        case .vertex(let model): model.totalTime
        }
    }

    /// The file's total movement, unscaled.
    public var totalDelta: Vector3 {
        switch self {
        case .skeletal(let animation): animation.totalDelta
        case .vertex(let model): model.totalDelta
        }
    }

    /// Returns a frame's bounds, unscaled and without the model's origin.
    ///
    /// - Parameter frame: A frame index inside the animation.
    /// - Returns: The frame's box.
    func bounds(ofFrame frame: Int) -> Bounds {
        switch self {
        case .skeletal(let animation): animation.frames[frame].bounds
        case .vertex(let model): model.frames[frame].bounds
        }
    }

    /// Returns a frame's movement, unscaled.
    ///
    /// - Parameter frame: A frame index inside the animation.
    /// - Returns: The movement.
    func delta(ofFrame frame: Int) -> Vector3 {
        switch self {
        case .skeletal(let animation): animation.frames[frame].delta
        case .vertex(let model): model.frames[frame].delta
        }
    }
}

/// One loaded animation of a model: its line of the `.tik` file, its frames and its commands with the frames
/// `last` and `end` resolved.
public struct TikiModelAnimation: Equatable, Sendable {
    /// The animation's line of the `.tik` file, with its commands as written.
    public var definition: TikiAnimationDefinition

    /// The animation file's frames.
    public var frames: TikiAnimationFrames

    /// The server commands, with `last` and `end` turned into the last frame's number and a frame past the end
    /// turned into 0 (`ResolveCommands`).
    public var serverCommands: [TikiCommand]

    /// The client commands, resolved as ``serverCommands`` are.
    public var clientCommands: [TikiCommand]

    /// The name the game plays the animation by.
    public var alias: String { definition.alias }

    /// Returns the commands a side runs.
    ///
    /// - Parameter side: The server or the client.
    /// - Returns: The resolved commands.
    public func commands(for side: TikiCommandSide) -> [TikiCommand] {
        side == .server ? serverCommands : clientCommands
    }
}

/// One surface of a model's mesh with what the `.tik` file's `surface` lines give it.
public struct TikiModelSurface: Equatable, Sendable {
    /// The mesh's name for the surface.
    public var name: String

    /// The flags the matching `surface` lines set, later lines changing earlier ones.
    public var flags: TikiSurfaceFlags

    /// The number of skins the last matching line with shaders names, or 0.
    public var skinCount: Int
}

/// Which side's commands a query answers with: the server game's, or the client game's (the reference's client
/// handles).
public enum TikiCommandSide: Equatable, Sendable {
    /// The `server` commands and the server `init` block.
    case server

    /// The `client` commands and the client `init` block.
    case client
}

/// A TIKI model loaded for the game: the `.tik` definition with its skeleton and animation files, and the
/// answers to the game's and the client game's model queries (`gi.Anim_*`, `gi.Frame_*`, `gi.Tag_*`, …).
///
/// Load one with ``init(named:reader:log:)``. Animations are numbered in alias order, as Ritual's caches,
/// saves and entity states number them, and an animation whose file doesn't load is left out.
///
/// ```swift
/// guard let model = TikiModel(named: "models/julie.tik", reader: { files[$0] }) else { return }
/// let run = model.animationIndex(named: "run") ?? 0
/// let hand = model.tagOrientation(model.tagIndex(named: "tag_weapon_right") ?? 0, animation: run, frame: 3)
/// ```
public struct TikiModel: Equatable, Sendable {
    /// The name the model was loaded by, as given.
    public var name: String

    /// The `.tik` definition, its animations sorted and filtered in step with ``animations``.
    public var definition: TikiModelDefinition

    /// The skeleton, or `nil` for a vertex-animated model or one whose skeleton didn't load.
    public var skeleton: SkeletalModel?

    /// The loaded animations, in alias order.
    public var animations: [TikiModelAnimation]

    /// The mesh's surfaces: the skeleton's, or the first loaded `.tan` file's.
    public var surfaces: [TikiModelSurface]

    /// The tags: the skeleton's bones, or the first loaded `.tan` file's tags.
    public var tagNames: [String]

    /// The box round every frame of every animation, moved by the `.tik` origin and unscaled, or a box of half
    /// size 4 when there are no frames or the box is absurd.
    public var bounds: Bounds

    /// The `.tik` scale.
    public var scale: Float { definition.scale }

    /// A Boolean value that indicates whether the model has a skeleton.
    public var isSkeletal: Bool { skeleton != nil }
}
