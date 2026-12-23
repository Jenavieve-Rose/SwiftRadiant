// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ShaderInfoForShader and EmitShader, id's q3map/shaders.c and q3map/writebsp.c
import RadiantMap

/// The shaders one compile has used, each face's own variant included (`shaderInfo[]`).
///
/// Ritual's faces carry `+surfaceparm` and `-surfaceparm` settings, a light, a colour and a lightmap
/// density of their own. A face with any of them gets a copy of its shader's info with those applied; faces
/// whose settings agree share the copy.
struct ShaderTable: Sendable {
    /// What a variant is made from: the shader's name and the face's settings.
    private struct Key: Hashable {
        /// The shader's lowercased name.
        var name: String
        /// The face's settings, in file order.
        var settings: [MapSurfaceSetting]
    }

    /// Where the infos come from.
    let source: GeometryShaders

    /// Every info used so far, by index.
    private(set) var infos: [ShaderInfo] = []

    /// The index of each variant made so far.
    private var indices: [Key: Int] = [:]

    /// The parsed info of each shader by lowercased name, before any face's settings.
    private var bases: [String: ShaderInfo] = [:]

    /// Creates an empty table.
    ///
    /// - Parameter source: Where the infos come from.
    init(source: GeometryShaders) {
        self.source = source
    }

    /// The info at an index.
    ///
    /// - Parameter index: The index.
    subscript(index: Int) -> ShaderInfo { infos[index] }

    /// The index of a shader's info with a face's settings applied, made if new.
    ///
    /// - Parameters:
    ///   - name: The shader's name, `textures/…`.
    ///   - settings: The face's Ritual settings.
    /// - Returns: The index.
    mutating func index(for name: String, settings: [MapSurfaceSetting] = []) -> Int {
        let key = Key(name: GeometryShaders.strippingExtension(name).lowercased(), settings: settings)
        if let found = indices[key] { return found }
        var info = base(for: name, key: key.name)
        for setting in settings { Self.apply(setting, to: &info) }
        infos.append(info)
        indices[key] = infos.count - 1
        return infos.count - 1
    }

    /// The index of an info made from another with other flags, as a brush's record needs.
    ///
    /// - Parameters:
    ///   - index: The info to copy.
    ///   - surfaceFlags: The copy's surface flags.
    ///   - contents: The copy's contents.
    /// - Returns: The copy's index.
    mutating func variant(of index: Int, surfaceFlags: UInt32, contents: UInt32) -> Int {
        let original = infos[index]
        if original.surfaceFlags == surfaceFlags && original.contents == contents { return index }
        let marker = MapSurfaceSetting.addParameter("\u{1}\(surfaceFlags) \(contents)")
        let key = Key(name: original.name.lowercased(), settings: [marker])
        if let found = indices[key] { return found }
        var info = original
        info.surfaceFlags = surfaceFlags
        info.contents = contents
        infos.append(info)
        indices[key] = infos.count - 1
        return infos.count - 1
    }

    /// The shader's info before any face's settings, parsed once.
    ///
    /// - Parameters:
    ///   - name: The shader's name.
    ///   - key: Its lowercased name without extension.
    /// - Returns: The info.
    private mutating func base(for name: String, key: String) -> ShaderInfo {
        if let found = bases[key] { return found }
        let info = source.info(for: name)
        bases[key] = info
        return info
    }

    /// Applies one of Ritual's face settings to an info.
    ///
    /// - Parameters:
    ///   - setting: The setting.
    ///   - info: The info to change.
    private static func apply(_ setting: MapSurfaceSetting, to info: inout ShaderInfo) {
        switch setting {
        case .addParameter(let name):
            SurfaceParameter.apply(name, isAdding: true, surfaceFlags: &info.surfaceFlags, contents: &info.contents)
        case .removeParameter(let name):
            SurfaceParameter.apply(
                name, isAdding: false, surfaceFlags: &info.surfaceFlags, contents: &info.contents)
        case .subdivisions(let value): info.faceSubdivisions = Float(value)
        case .density(let value): info.lightmapSampleSize = Int(value)
        case .light(let value): info.value = Int32(value)
        case .color(let value): info.lightColor = Vec3(Float(value.x), Float(value.y), Float(value.z))
        }
    }
}
