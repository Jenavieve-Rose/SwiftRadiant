// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/fakkcompat/fc_tiki.cpp` `DescribeModel`, and `TikiDump_f` in
// `engine/fakkcompat/fc_commands.cpp`
import RadiantFoundation

extension TikiModel {
    /// Returns the model's answers to the game's queries as text, one line for the model and one per animation
    /// (`DescribeModel`), as the reference's `tikidump` prints them after `tiki `.
    ///
    /// The model's line has its name, counts of animations, surfaces, tags and skins, and its box at scale 1
    /// without the `.tik` scale; each animation's line its number, alias, frames, time, first frame's time,
    /// scaled delta and flags.
    ///
    /// ```swift
    /// model.describe()[0]  // "models/aerial.tik anims 12 surfaces 3 tags 53 skins 1 bounds -72.553 …"
    /// ```
    ///
    /// - Returns: The lines, without line ends.
    public func describe() -> [String] {
        let (lo, hi) = (bounds.minimum, bounds.maximum)
        let box = [lo.x, lo.y, lo.z, hi.x, hi.y, hi.z]
        var lines = [
            "\(name) anims \(animations.count) surfaces \(surfaces.count) tags \(tagNames.count) skins \(skinCount)"
                + " bounds " + Self.fixed(box, places: 3)
        ]
        for index in animations.indices {
            let d = delta(animation: index)
            let times = Self.fixed([time(animation: index)], places: 4)
            let frameTime = Self.fixed([frameTime(animation: index, frame: 0)], places: 4)
            lines.append(
                "  \(index) \(animations[index].alias) frames \(frameCount(animation: index)) time \(times)"
                    + " frametime \(frameTime) delta \(Self.fixed([d.x, d.y, d.z], places: 3))"
                    + " flags \(flags(animation: index).rawValue)")
        }
        return lines
    }

    /// Returns numbers printed as `%.Nf` prints them, a float widened to a double, separated by spaces.
    ///
    /// - Parameters:
    ///   - values: The numbers.
    ///   - places: The digits after the point.
    /// - Returns: The text.
    private static func fixed(_ values: [Float], places: Int) -> String {
        values.map { Double($0).fixedPointText(fractionDigits: places) }.joined(separator: " ")
    }
}
