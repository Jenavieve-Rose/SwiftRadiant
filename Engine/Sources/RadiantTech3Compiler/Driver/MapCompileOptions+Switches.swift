// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: main's switch parsing, id's q3map/bsp.c, q3map/vis.c and q3map/light.c

/// A switch the compiler can't use.
public struct SwitchError: Error, Equatable, Sendable {
    /// What is wrong.
    public let message: String
}

extension MapCompileOptions {
    /// Applies switches as the original tools spell them.
    ///
    /// ```swift
    /// var options = MapCompileOptions()
    /// try options.apply(["-fastvis", "-farplane", "3500"])
    /// ```
    ///
    /// - Parameter words: The switches, each number after its switch.
    /// - Throws: ``SwitchError`` for a switch the compiler doesn't know or a number that is missing or wrong; the
    ///   options are then unchanged.
    public mutating func apply(_ words: [String]) throws(SwitchError) {
        var options = self
        var rest = words[...]
        while let flag = rest.popFirst() {
            if options.apply(flag) { continue }
            guard Self.takesNumber(flag) else { throw SwitchError(message: "unknown switch \(flag)") }
            guard let text = rest.popFirst() else { throw SwitchError(message: "\(flag) needs a value") }
            try options.apply(flag, number: text)
        }
        self = options
    }

    /// Returns whether a number follows a switch.
    ///
    /// - Parameter flag: The switch.
    /// - Returns: `true` if one does.
    public static func takesNumber(_ flag: String) -> Bool { ["-window", "-threads", "-farplane"].contains(flag) }

    /// Applies a switch that takes a number.
    ///
    /// - Parameters:
    ///   - flag: The switch.
    ///   - text: The number.
    /// - Throws: ``SwitchError`` when the number is wrong.
    private mutating func apply(_ flag: String, number text: String) throws(SwitchError) {
        if flag == "-farplane" {
            guard let distance = Float(text), distance >= 0 else {
                throw SwitchError(message: "-farplane needs a distance of 0 or more")
            }
            farplane = distance
            return
        }
        guard let number = Int(text), number >= 1 else {
            throw SwitchError(message: "\(flag) needs a number of 1 or more")
        }
        if flag == "-window" { visWindow = number } else { concurrency = number }
    }

    /// Applies a switch that takes no value.
    ///
    /// - Parameter flag: The word.
    /// - Returns: Whether the word is such a switch.
    private mutating func apply(_ flag: String) -> Bool {
        switch flag {
        // Skipping visibility wins over a quick estimate, whichever comes first.
        case "-fastvis": if vis != .none { vis = .fast }
        case "-novis": vis = .none
        case "-oldvis": visMethod = .portals
        case "-nofarplane": noFarplane = true
        case "-nolight": lights = false
        case "-noextra": extraSampling = false
        case "-fixbugs": fixesKnownBugs = true
        case "-nodetail": geometry.noDetail = true
        case "-nowater": geometry.noWater = true
        case "-fulldetail": geometry.fullDetail = true
        default: return false
        }
        return true
    }
}
