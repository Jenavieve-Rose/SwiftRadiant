// SPDX-License-Identifier: GPL-2.0-or-later
import Metal
import simd

/// A corner of a face as the shaders read it (`SceneVertex`, `Shaders/Layouts.metal`).
struct SceneVertex: Equatable, BitwiseCopyable, Sendable {
    /// The bit of ``object`` that says the texture place counts texels and not parts of the picture.
    static let countsTexels: UInt32 = 1 << 31

    /// The position.
    var x: Float, y: Float, z: Float

    /// The place on the texture.
    var u: Float, v: Float

    /// The direction the face looks in, and its opacity, as four signed bytes.
    var normal: UInt32

    /// The object's slot, with ``countsTexels``.
    var object: UInt32

    /// The material's position in the material buffer.
    var material: UInt32

    /// Creates a corner.
    ///
    /// - Parameters:
    ///   - position: The position.
    ///   - texture: The place on the texture.
    ///   - normal: The direction the face looks in and its opacity, from ``pack(normal:opacity:)``.
    ///   - object: The object's slot, with ``countsTexels``.
    ///   - material: The material's position.
    init(position: SIMD3<Double>, texture: SIMD2<Double>, normal: UInt32, object: UInt32, material: UInt32) {
        (x, y, z) = (Float(position.x), Float(position.y), Float(position.z))
        (u, v) = (Float(texture.x), Float(texture.y))
        self.normal = normal
        self.object = object
        self.material = material
    }

    /// Packs a direction and an opacity into four signed bytes.
    ///
    /// - Parameters:
    ///   - normal: The direction, one unit long.
    ///   - opacity: The opacity from 0 to 1.
    /// - Returns: The bytes, x in the lowest.
    static func pack(normal: SIMD3<Double>, opacity: Float) -> UInt32 {
        let parts = SIMD4<Float>(Float(normal.x), Float(normal.y), Float(normal.z), opacity)
        let bytes = SIMD4<Int8>((parts.clamped(lowerBound: -.one, upperBound: .one) * 127).rounded(.toNearestOrEven))
        return (0..<4).reduce(0) { $0 | UInt32(UInt8(bitPattern: bytes[$1])) << UInt32($1 * 8) }
    }
}

/// A line of the scene (`SceneLine`, `Shaders/Layouts.metal`).
struct SceneLine: Equatable, BitwiseCopyable, Sendable {
    /// Where it starts.
    var x: Float = 0, y: Float = 0, z: Float = 0

    /// The object's slot.
    var object: UInt32 = 0

    /// Where it ends.
    var endX: Float = 0, endY: Float = 0, endZ: Float = 0

    /// Fills the line up to 32 bytes.
    private var unused: UInt32 = 0

    /// A line of no length, which draws nothing.
    static let none = SceneLine()

    /// Creates a line of no length.
    private init() {}

    /// Creates a line.
    ///
    /// - Parameters:
    ///   - start: Where it starts.
    ///   - end: Where it ends.
    ///   - object: The object's slot.
    init(_ start: SIMD3<Double>, _ end: SIMD3<Double>, object: UInt32) {
        (x, y, z) = (Float(start.x), Float(start.y), Float(start.z))
        (endX, endY, endZ) = (Float(end.x), Float(end.y), Float(end.z))
        self.object = object
    }
}

/// How an object is shown, which changes without its shape (`ObjectState`, `Shaders/Layouts.metal`).
public struct ObjectState: Equatable, BitwiseCopyable, Sendable {
    /// What is true of an object.
    public struct Flags: OptionSet, BitwiseCopyable, Sendable {
        /// The bits.
        public let rawValue: UInt32

        /// Creates flags from bits.
        ///
        /// - Parameter rawValue: The bits.
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        /// The object isn't drawn.
        public static let hidden = Flags(rawValue: 1)

        /// The object is selected.
        public static let selected = Flags(rawValue: 2)

        /// The object is locked, and drawn fainter in the flat views.
        public static let locked = Flags(rawValue: 4)

        /// The object has a colour of its own.
        public static let colored = Flags(rawValue: 8)

        /// It is a guide, whose lines keep their own colour and strength.
        static let guide = Flags(rawValue: 16)
    }

    /// What is true of the object.
    public var flags: Flags

    /// The object's own colour, red in the lowest byte.
    private var packedColor: UInt32 = .max

    /// Creates a state.
    ///
    /// - Parameters:
    ///   - flags: What is true of the object.
    ///   - color: The object's colour, or `nil` for the view's.
    public init(flags: Flags = [], color: SIMD3<Float>? = nil) {
        self.flags = flags
        guard let color else { return }
        self.flags.insert(.colored)
        let bytes = SIMD3<UInt32>(color.clamped(lowerBound: .zero, upperBound: .one) * 255)
        packedColor = bytes.x | bytes.y << 8 | bytes.z << 16 | 0xFF00_0000
    }

    /// Creates the state of a guide.
    ///
    /// - Parameter guide: The guide.
    init(guide: SceneGuide) {
        self.init(flags: [.selected, .guide], color: guide.color)
        packedColor = packedColor & 0xFF_FFFF | UInt32(min(1, max(0, guide.strength)) * 255) << 24
    }
}

/// A texture and how it is drawn (`Material`, `Shaders/Layouts.metal`).
struct MaterialRecord: BitwiseCopyable {
    /// The texture.
    var texture: MTLResourceID

    /// One divided by the picture's width and height.
    var inverseSize: SIMD2<Float>

    /// What the picture's own opacity is multiplied by.
    var opacity: Float = 1
}

/// What a view's shaders need (`ViewUniforms`, `Shaders/Layouts.metal`).
struct ViewUniforms: BitwiseCopyable {
    /// Turns a point of the map into a place in the view.
    var clip: simd_float4x4

    /// The colour of the lines of objects without a colour of their own.
    var line: SIMD4<Float>

    /// The colour of what is selected.
    var accent: SIMD4<Float>

    /// The background.
    var background: SIMD4<Float>

    /// The grid's fine lines.
    ///
    /// The fourth part is how strong they are.
    var grid: SIMD4<Float>

    /// The view's size in pixels, then the width of a line in pixels and the pixels in a point.
    var size: SIMD4<Float>

    /// A flat view's middle, then pixels for each unit and the grid's step.
    ///
    /// In a 3D view, the viewer's place on the floor, and the step of the floor's grid.
    var flat: SIMD4<Float>

    /// How 3D faces are drawn: 0 for textured and 1 for flat.
    var style: UInt32

    /// The strength of the hidden part of a selected line: enough to find it behind a wall, but clearly behind.
    var hiddenStrength: Float = 0.35

    /// Fills the structure up to a multiple of 16 bytes.
    private var unused: SIMD2<Float> = .zero

    /// Creates the uniforms.
    ///
    /// - Parameters:
    ///   - clip: Turns a point of the map into a place in the view.
    ///   - theme: The view's colours.
    ///   - size: The view's size in pixels, a line's width in pixels, and the pixels in a point.
    ///   - flat: A flat view's middle, pixels for each unit and the grid's step.
    ///   - style: How faces are drawn.
    init(clip: simd_float4x4, theme: ViewTheme, size: SIMD4<Float>, flat: SIMD4<Float>, style: UInt32) {
        self.clip = clip
        line = SIMD4(theme.line, 1)
        accent = SIMD4(theme.accent, 1)
        background = SIMD4(theme.background, 1)
        grid = SIMD4(theme.grid, theme.gridStrength)
        self.size = size
        self.flat = flat
        self.style = style
    }
}
