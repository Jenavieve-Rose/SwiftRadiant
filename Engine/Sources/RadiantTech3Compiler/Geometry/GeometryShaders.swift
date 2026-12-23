// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseShaderFile, ShaderInfoForShader and LoadShaderImage, id's q3map/shaders.c

public import RadiantImages
public import RadiantShaders

/// The size and average colour of a shader's image, which texture coordinates and light colours need.
public struct GeometryImage: Equatable, Sendable {
    /// The width in texels.
    public var width: Int

    /// The height in texels.
    public var height: Int

    /// The average of each channel, 0 to 255.
    public var averageColor: SIMD3<Float>

    /// The sum of each channel over the texels, added in `float` as q3map adds it.
    public var colorSum: SIMD3<Float>

    /// Creates an image description.
    ///
    /// - Parameters:
    ///   - width: The width in texels.
    ///   - height: The height in texels.
    ///   - averageColor: The average of each channel, 0 to 255.
    public init(width: Int, height: Int, averageColor: SIMD3<Float>) {
        self.width = width
        self.height = height
        self.averageColor = averageColor
        self.colorSum = averageColor * Float(width * height)
    }

    /// Describes a decoded image (`LoadShaderImage` after the file is read).
    ///
    /// - Parameter image: The decoded pixels.
    public init(image: RGBAImage) {
        var sum = SIMD3<Float>.zero
        let count = image.width * image.height
        for pixel in 0..<count {
            let base = pixel * RGBAImage.bytesPerPixel
            sum += SIMD3(Float(image.pixels[base]), Float(image.pixels[base + 1]), Float(image.pixels[base + 2]))
        }
        self.init(width: image.width, height: image.height, averageColor: count > 0 ? sum / Float(count) : .zero)
        colorSum = sum
    }
}

/// The shaders a compile uses, as the BSP stage sees them (`shaderInfo[]`).
///
/// Built from the game's shader scripts, Ritual's `scripts/surfacelist.txt` of surface types, and a way to
/// find a shader's image. A shader no script defines is a plain solid texture, as in q3map.
public struct GeometryShaders: Sendable {
    /// The scripts' shaders by lowercased name.
    let library: ShaderLibrary

    /// The surface type flags by lowercased texture name under `textures/`, without its extension.
    ///
    /// The first line for a name wins, even one with no type: `eden/wl_window1.blend` hides the
    /// `eden/wl_window1 m` after it. Ritual's files bear this out: none of the windows that follow such a line
    /// is metal in `homes2evil.bsp`, nor `eden/LT_edenlt19` after its `.glow` line.
    let surfaceTypes: [String: UInt32]

    /// Finds the image for a path without extension, such as `textures/swamps/fl_swamp6`.
    let image: @Sendable (String) -> GeometryImage?

    /// Reads a game file by path, such as a static model's `.tik` and `.tan` files; with none, static models are
    /// not baked.
    let files: (@Sendable (String) -> [UInt8]?)?

    /// Creates the shader set.
    ///
    /// - Parameters:
    ///   - library: The game's shader scripts.
    ///   - surfaceList: The text of `scripts/surfacelist.txt`, or `nil` when there is none.
    ///   - image: Finds the image for a path without extension; `nil` when there is none, which leaves a 64 by
    ///     64 white image as q3map does.
    ///   - files: Reads a game file by path, `nil` for a file there isn't, which baking static models needs: a
    ///     model whose `.tik` file is missing stops the compile, as it stops Ritual's. With no reader the
    ///     compile bakes none.
    public init(
        library: ShaderLibrary, surfaceList: String?, image: @escaping @Sendable (String) -> GeometryImage?,
        files: (@Sendable (String) -> [UInt8]?)? = nil
    ) {
        self.library = library
        self.image = image
        self.files = files
        var types: [String: UInt32] = [:]
        for line in (surfaceList ?? "").split(whereSeparator: \.isNewline) {
            let words = line.split(whereSeparator: \.isWhitespace)
            guard let first = words.first else { continue }
            let name = Self.strippingExtension(first.lowercased())
            guard types[name] == nil else { continue }
            let letter = words.count >= 2 ? words[1].lowercased().first : nil
            types[name] = letter.flatMap { SurfaceParameter.typeLetters[$0] } ?? 0
        }
        surfaceTypes = types
    }

    /// The info for a shader, parsed from its script or q3map's default (`ShaderInfoForShader`).
    ///
    /// - Parameter requested: The shader's name, `textures/…`, an extension allowed.
    /// - Returns: The info.
    func info(for requested: String) -> ShaderInfo {
        let name = Self.strippingExtension(requested)
        guard let definition = library.find(name) else {
            var info = ShaderInfo(name: name)
            loadImage(into: &info, lightImage: nil, editorImage: nil)
            addSurfaceType(to: &info, editorImage: nil)
            return info
        }
        var info = ShaderInfo(name: definition.name)
        var lightImage: String?
        for line in definition.general where line.condition != .never {
            parse(line.arguments, into: &info, lightImage: &lightImage)
        }
        if definition.stages.contains(where: { stage in
            stage.lines.contains { $0.arguments.first?.lowercased() == "deformvertexes" && Self.isAutosprite($0) }
        }) || definition.general.contains(where: Self.isAutosprite) {
            info.autosprite = true
            info.contents = SurfaceParameter.table["detail"]?.contents ?? 0
        }
        loadImage(into: &info, lightImage: lightImage, editorImage: definition.editorImage)
        addSurfaceType(to: &info, editorImage: definition.editorImage)
        return info
    }

    /// Whether a line is `deformVertexes autosprite` or `autosprite2`.
    ///
    /// - Parameter line: The line.
    /// - Returns: Whether it makes the shader a sprite.
    private static func isAutosprite(_ line: ShaderLine) -> Bool {
        line.arguments.count >= 2 && line.arguments[0].lowercased() == "deformvertexes"
            && line.arguments[1].lowercased().hasPrefix("autosprite")
    }

    /// Adds the surface type `surfacelist.txt` gives the shader, or else its editor image.
    ///
    /// The shader's own name is looked up first, then its `qer_editorimage`: `wl_glass1_xlucent` is metal by its
    /// image `wl_glass1`, `wl_fakkhousewindow` grill by its name though its image `wl_glass4` is metal. This
    /// gives every brush side's type in six retail maps (381 shaders).
    ///
    /// - Parameters:
    ///   - info: The info to change.
    ///   - editorImage: The shader's editor image, if it names one.
    private func addSurfaceType(to info: inout ShaderInfo, editorImage: String?) {
        for candidate in [info.name, editorImage].compactMap({ $0 }) {
            let lowered = Self.strippingExtension(candidate.lowercased())
            let key = lowered.hasPrefix("textures/") ? String(lowered.dropFirst("textures/".count)) : lowered
            if let flags = surfaceTypes[key] {
                info.surfaceFlags |= flags
                return
            }
        }
    }

    /// Sets the image size and colour from the light image, editor image or shader name, in that order.
    ///
    /// - Parameters:
    ///   - info: The info to change.
    ///   - lightImage: The `q3map_lightimage` path, if any.
    ///   - editorImage: The `qer_editorimage` path, if any.
    private func loadImage(into info: inout ShaderInfo, lightImage: String?, editorImage: String?) {
        let candidates = [lightImage, editorImage, info.name].compactMap { $0 }.filter { !$0.isEmpty }
        for candidate in candidates {
            guard let found = image(Self.strippingExtension(candidate)) else { continue }
            info.hasImage = true
            info.width = found.width
            info.height = found.height
            // `ColorNormalize` of the sum: times a float reciprocal, so the largest channel can be 0.99999994.
            let largest = max(found.colorSum.x, found.colorSum.y, found.colorSum.z)
            info.color = largest > 0 ? found.colorSum * Float(1 / Double(largest)) : Vec3(1, 1, 1)
            return
        }
    }

    /// The name without its last extension (`StripExtension`).
    ///
    /// - Parameter name: The name.
    /// - Returns: The name up to its last `.` after the last `/`.
    static func strippingExtension(_ name: String) -> String {
        guard let dot = name.lastIndex(of: "."), !name[dot...].contains("/") else { return name }
        return String(name[..<dot])
    }
}
