// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/formats/src/tikimodel.cpp` `LoadTikiModel`, `AddBounds`, `ResolveCommands`
// and `CompareNoCase`
public import RadiantFoundation

extension TikiModel {
    /// The half size of the box a model gets when it has no frames or an absurd box.
    public static let defaultHalfSize: Float = 4

    /// The largest diagonal a model's box may have before it is taken as absurd (openmohaa's sanity limit).
    public static let largestBoundsSize: Float = 100_000

    /// Loads a TIKI model: parses the `.tik` file, then reads its skeleton and one file per animation
    /// (`LoadTikiModel`), or fails for a name that isn't a `.tik` file (a brush model or a sprite) or a `.tik` file
    /// that doesn't parse.
    ///
    /// A skeleton that doesn't load leaves the model without surfaces or tags, and its animations are then read
    /// as `.tan` files, which they aren't, so they are all left out. An animation whose file is missing or
    /// unreadable is left out, so those after it move down a number, as retail's caches have them.
    ///
    /// ```swift
    /// let model = TikiModel(named: "models/julie.tik") { files[$0] }
    /// ```
    ///
    /// - Parameters:
    ///   - asked: The model's game path, as the game names it. Any case, with `/` or `\`.
    ///   - reader: Returns a file's contents by game path, or `nil` when there is none.
    ///   - log: Receives the developer messages the reference prints with `Com_DPrintf`.
    public init?(named asked: String, reader: (String) -> [UInt8]?, log: (String) -> Void = { _ in }) {
        let path = TikiScript.normalised(asked)
        guard path.hasSuffix(".tik") else { return nil }
        guard let text = reader(path) else {
            log("TIKI: \(path): could not read \(path)")
            return nil
        }
        do {
            definition = try TikiScript.parse(text, file: path, reader: reader)
        } catch {
            log("TIKI: \(path): \(error)")
            return nil
        }
        name = asked
        skeleton = Self.skeleton(of: definition, path: path, reader: reader, log: log)
        surfaces = (skeleton?.surfaces.map(\.name) ?? []).map(Self.surface)
        tagNames = skeleton?.bones.map(\.name) ?? []
        animations = []
        bounds = .empty
        loadAnimations(path: path, reader: reader, log: log)
        applySurfaceLines()
    }

    /// Reads the skeleton a definition names.
    ///
    /// - Returns: The skeleton, or `nil` when the definition names none or it doesn't load.
    private static func skeleton(
        of definition: TikiModelDefinition, path: String, reader: (String) -> [UInt8]?, log: (String) -> Void
    ) -> SkeletalModel? {
        let file = definition.skeletonModel
        guard !file.isEmpty else { return nil }
        guard let bytes = reader(file) else {
            log("TIKI: \(path): skeleton \(file): could not read \(file)")
            return nil
        }
        do {
            return try SkeletalModel(bytes: bytes, file: file)
        } catch {
            log("TIKI: \(path): skeleton \(file): \(error)")
            return nil
        }
    }

    /// Returns a surface with no flags or skins yet.
    private static func surface(named name: String) -> TikiModelSurface {
        TikiModelSurface(name: name, flags: [], skinCount: 0)
    }

    /// Sorts the animations by alias, loads each one's file, leaves out those that don't load, and sets the
    /// model's box from every frame.
    private mutating func loadAnimations(path: String, reader: (String) -> [UInt8]?, log: (String) -> Void) {
        let sorted = Self.sortedByAlias(definition.animations)
        var union = BoundsUnion()
        var kept: [TikiAnimationDefinition] = []
        for line in sorted {
            let frames = reader(line.file).flatMap { loadFrames($0, file: line.file) }
            let count = frames?.frameCount ?? 0
            if count == 0 { log("TIKI: \(path): animation \(line.alias) (\(line.file)) did not load") }
            let server = Self.resolved(line.server, frameCount: max(count, 1), model: path, alias: line.alias, log)
            let client = Self.resolved(line.client, frameCount: max(count, 1), model: path, alias: line.alias, log)
            guard let frames else { continue }
            for frame in 0..<count { union.add(frames.bounds(ofFrame: frame)) }
            kept.append(line)
            animations.append(
                TikiModelAnimation(definition: line, frames: frames, serverCommands: server, clientCommands: client))
        }
        definition.animations = kept
        bounds = union.modelBounds(origin: definition.origin)
    }

    /// Decodes an animation file as the model's kind of animation; a vertex-animated file also gives the model
    /// its surfaces and tags when it has none yet.
    ///
    /// - Returns: The frames, or `nil` when the file doesn't decode or has no frames.
    private mutating func loadFrames(_ bytes: [UInt8], file: String) -> TikiAnimationFrames? {
        if skeleton != nil {
            guard let animation = try? SkeletalAnimation(bytes: bytes, file: file), !animation.frames.isEmpty
            else { return nil }
            return .skeletal(animation)
        }
        guard let model = try? TANModel(bytes: bytes, file: file), !model.frames.isEmpty else { return nil }
        if surfaces.isEmpty && tagNames.isEmpty {
            surfaces = model.surfaces.map { Self.surface(named: $0.name) }
            tagNames = model.tags.map(\.name)
        }
        return .vertex(model)
    }

    /// Returns the animations sorted by alias, keeping the file's order among equal aliases.
    ///
    /// The engine's `Q_stricmp` order: letters compared in upper case, so `_` sorts after them.
    static func sortedByAlias(_ animations: [TikiAnimationDefinition]) -> [TikiAnimationDefinition] {
        let order = animations.indices.sorted { left, right in
            let order = compareNoCase(animations[left].alias, animations[right].alias)
            return order != 0 ? order < 0 : left < right
        }
        return order.map { animations[$0] }
    }

    /// Compares two aliases with ASCII letters as upper case, bytes unsigned, a shorter text first
    /// (`CompareNoCase`).
    ///
    /// - Returns: A negative number, 0 or a positive number.
    static func compareNoCase(_ first: String, _ second: String) -> Int {
        let a = first.gameBytes.map(\.uppercasedASCII)
        let b = second.gameBytes.map(\.uppercasedASCII)
        for (x, y) in zip(a, b) where x != y { return x < y ? -1 : 1 }
        return a.count == b.count ? 0 : (a.count < b.count ? -1 : 1)
    }

    /// Resolves an animation's commands for its frame count (`ResolveCommands`).
    ///
    /// `last` and `end` become the last frame; a frame past the end becomes 0, with a message.
    static func resolved(
        _ commands: [TikiCommand], frameCount: Int, model: String, alias: String, _ log: (String) -> Void
    ) -> [TikiCommand] {
        commands.map { command in
            var command = command
            if command.frame == TikiFrame.last || command.frame == TikiFrame.end {
                command.frame = frameCount > 0 ? frameCount - 1 : 0
            } else if command.frame >= frameCount && frameCount > 0 {
                log("TIKI: frame \(command.frame) of \(alias) in \(model) is past its \(frameCount) frames")
                command.frame = 0
            }
            return command
        }
    }

    /// Gives each surface the flags and skin count of the `surface` lines that name it: one name, `all`, or a
    /// prefix ending in `*`, later lines changing earlier ones.
    private mutating func applySurfaceLines() {
        for line in definition.surfaces {
            for index in surfaces.indices where line.matches(surface: surfaces[index].name) {
                surfaces[index].flags.formUnion(line.setFlags)
                surfaces[index].flags.subtract(line.clearFlags)
                if !line.shaders.isEmpty { surfaces[index].skinCount = line.shaders.count }
            }
        }
    }
}

/// The union of frames' boxes as the reference builds a model's (`AddBounds`): the first frame sets both
/// corners, whatever its values.
struct BoundsUnion {
    /// Whether no frame has been added.
    private var isEmpty = true

    /// The lowest corner so far.
    private var mins = Vector3(0, 0, 0)

    /// The highest corner so far.
    private var maxs = Vector3(0, 0, 0)

    /// Adds a frame's box.
    ///
    /// - Parameter box: The frame's box.
    mutating func add(_ box: Bounds) {
        for axis in 0..<3 {
            if isEmpty || box.minimum[axis] < mins[axis] { mins[axis] = box.minimum[axis] }
            if isEmpty || box.maximum[axis] > maxs[axis] { maxs[axis] = box.maximum[axis] }
        }
        isEmpty = false
    }

    /// Returns the model's box: the union moved by the origin, or the default box when no frame was added or
    /// the union's diagonal is absurd.
    ///
    /// - Parameter origin: The `.tik` origin.
    /// - Returns: The box.
    func modelBounds(origin: Vector3) -> Bounds {
        let (dx, dy, dz) = (maxs.x - mins.x, maxs.y - mins.y, maxs.z - mins.z)
        let size = (dx * dx + dy * dy + dz * dz).squareRoot()
        guard !isEmpty, !(size > TikiModel.largestBoundsSize) else {
            let half = TikiModel.defaultHalfSize
            return Bounds(minimum: Vector3(repeating: -half), maximum: Vector3(repeating: half))
        }
        return Bounds(minimum: mins + origin, maximum: maxs + origin)
    }
}
