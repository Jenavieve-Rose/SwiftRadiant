// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseShaderFile, id's q3map/shaders.c

extension GeometryShaders {
    /// Applies one general line of a shader script to its info (the keyword loop of `ParseShaderFile`).
    ///
    /// Ritual's `surfaceLight`, `surfaceColor`, `surfaceAngle` and `surfaceDensity` are read beside id's
    /// `q3map_*` keywords; `subdivisions` is the same as `tesssize`.
    ///
    /// - Parameters:
    ///   - arguments: The keyword and its arguments.
    ///   - info: The info to change.
    ///   - lightImage: Set to the `q3map_lightimage` path.
    func parse(_ arguments: [String], into info: inout ShaderInfo, lightImage: inout String?) {
        guard let keyword = arguments.first?.lowercased() else { return }
        let first = arguments.count > 1 ? arguments[1] : ""
        let number = Float(first) ?? 0
        switch keyword {
        case "surfaceparm":
            SurfaceParameter.apply(first, isAdding: true, surfaceFlags: &info.surfaceFlags, contents: &info.contents)
        case "q3map_lightimage": lightImage = first
        case "q3map_surfacelight", "surfacelight": info.value = Int32(number)
        case "q3map_lightsubdivide": info.lightSubdivide = number
        case "q3map_lightmapsamplesize", "surfacedensity": info.lightmapSampleSize = Int(number)
        case "q3map_notjunc": info.noTJunctions = true
        case "q3map_globaltexture": info.globalTexture = true
        case "q3map_backsplash":
            info.backsplashFraction = number * 0.01
            info.backsplashDistance = arguments.count > 2 ? Float(arguments[2]) ?? 0 : 0
        case "light": info.hasFlare = true
        case "q3map_sun": info.surfaceFlags |= 1 << 2
        case "tesssize", "subdivisions": info.subdivisions = number
        case "cull": info.twoSided = ["none", "twosided", "disable"].contains(first.lowercased())
        case "surfaceangle": info.lightAngle = number
        case "surfacecolor":
            guard arguments.count >= 4 else { return }
            info.lightColor = Vec3(Float(arguments[1]) ?? 0, Float(arguments[2]) ?? 0, Float(arguments[3]) ?? 0)
        default: return
        }
    }
}
