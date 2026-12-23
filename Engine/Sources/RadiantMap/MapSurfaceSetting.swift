// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the face and patch settings Ritual's editor writes, as the map sources of Ritual's tools have them
// (no source)

import RadiantFoundation

/// One of Ritual's settings for a face or a patch, written after its flags in the map file.
///
/// Ritual's editor writes them when a face's surface inspector differs from the shader: a surface parameter
/// turned on or off, the curve subdivision, the surface's density, and a light the surface gives off with
/// its colour. id's formats have none of them; the 38 maps of Ritual's tools use exactly these six.
///
/// ```
/// common/clip 0 0 0.00 1 1 65536 16529 0 -surfaceparm solid +surfaceparm monsterclip
/// ( 3 3 0 536870912 0 subdivisions 32.496174 )
/// ```
public enum MapSurfaceSetting: Hashable, Sendable {
    /// `+surfaceparm name`: the face has a surface parameter its shader lacks.
    case addParameter(String)

    /// `-surfaceparm name`: the face lacks a surface parameter its shader has.
    case removeParameter(String)

    /// `subdivisions n`: a patch's curve subdivision, in units.
    case subdivisions(Double)

    /// `surfaceDensity n`: the surface's density.
    case density(Double)

    /// `surfaceLight n`: the light the surface gives off.
    case light(Double)

    /// `surfaceColor r g b`: the colour of that light, each from 0 to 1.
    case color(SIMD3<Double>)

    /// The word that starts the setting in the file.
    public var keyword: String {
        switch self {
        case .addParameter: "+surfaceparm"
        case .removeParameter: "-surfaceparm"
        case .subdivisions: "subdivisions"
        case .density: "surfaceDensity"
        case .light: "surfaceLight"
        case .color: "surfaceColor"
        }
    }

    /// The words after ``keyword``, as the map writer gives them.
    public var arguments: [String] {
        switch self {
        case .addParameter(let name), .removeParameter(let name): [name]
        case .subdivisions(let value), .density(let value), .light(let value): [MapNumber.text(value)]
        case .color(let color): [color.x, color.y, color.z].map(MapNumber.text)
        }
    }

    /// Reads one setting whose keyword has been read.
    ///
    /// - Parameters:
    ///   - keyword: The setting's first word.
    ///   - tokenizer: The reader, at the setting's first argument; its arguments must be on the same line.
    /// - Returns: The setting.
    /// - Throws: ``MalformedDataError`` for a word that starts no setting, or a missing argument.
    static func read(
        keyword: String, from tokenizer: inout MapTokenizer
    ) throws(MalformedDataError) -> MapSurfaceSetting {
        switch keyword {
        case "+surfaceparm": .addParameter(try tokenizer.required(crossingLines: false))
        case "-surfaceparm": .removeParameter(try tokenizer.required(crossingLines: false))
        case "subdivisions": .subdivisions(try MapNumber.read(from: &tokenizer))
        case "surfaceDensity": .density(try MapNumber.read(from: &tokenizer))
        case "surfaceLight": .light(try MapNumber.read(from: &tokenizer))
        case "surfaceColor":
            .color([
                try MapNumber.read(from: &tokenizer), try MapNumber.read(from: &tokenizer),
                try MapNumber.read(from: &tokenizer),
            ])
        default: throw tokenizer.error("unknown surface setting \(keyword)")
        }
    }
}
