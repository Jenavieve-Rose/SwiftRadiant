// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

/// The words of a map file that stand for one object, as the file has them.
///
/// It is a view into the file's one copy in memory. Besides the object it holds what comes before it, back to
/// the object before, and a comment that ends its last line. Every byte of a file is in exactly one text, so
/// writing the texts in order gives the file again.
///
/// ```
///  // brush 3                  ← the lead
///  { … }                       ← the body
///        // the north wall     ← the trail
/// ```
struct MapText: Sendable {
    /// The lead, the body and the trail together.
    let bytes: ArraySlice<UInt8>

    /// The length of ``lead``.
    private let leadCount: Int32

    /// The length of ``trail``.
    private let trailCount: Int32

    /// A Boolean value that indicates whether the lead belongs here.
    ///
    /// It is `false` for an object that was copied, whose lead is made anew when it is written.
    let hasLead: Bool

    /// Creates a text.
    ///
    /// - Parameters:
    ///   - bytes: The file, or any bytes that hold the text.
    ///   - range: The whole text's place in `bytes`.
    ///   - body: The body's place in `bytes`, inside `range`.
    init(bytes: [UInt8], range: Range<Int>, body: Range<Int>) {
        self.bytes = bytes[range]
        leadCount = Int32(clamping: body.lowerBound - range.lowerBound)
        trailCount = Int32(clamping: range.upperBound - body.upperBound)
        hasLead = true
    }

    /// Creates a text from another one with some of its parts left out.
    ///
    /// - Parameters:
    ///   - text: The text.
    ///   - keepsLead: `false` to have the lead made anew.
    ///   - keepsTrail: `false` to leave out the trail.
    init(_ text: MapText, keepsLead: Bool, keepsTrail: Bool) {
        bytes = keepsTrail ? text.bytes : text.bytes.dropLast(Int(text.trailCount))
        leadCount = text.leadCount
        trailCount = keepsTrail ? text.trailCount : 0
        hasLead = text.hasLead && keepsLead
    }

    /// What comes before the object: line breaks, spaces and comments.
    var lead: ArraySlice<UInt8> { bytes.prefix(Int(leadCount)) }

    /// The object's own words, with what separates them.
    var body: ArraySlice<UInt8> { bytes.dropFirst(Int(leadCount)).dropLast(Int(trailCount)) }

    /// The comment that follows the object on its last line, with the spaces before it, or nothing.
    var trail: ArraySlice<UInt8> { bytes.suffix(Int(trailCount)) }

    /// A Boolean value that indicates whether the trail is QuArK's `//TX1` or `//TX2`.
    ///
    /// Quake's tools ignore it. QuArK and the compilers that know it place the face's texture by the face's three
    /// points instead of the numbers after its name.
    var isQuArKPlaced: Bool { trail.drop(while: \.isGameWhitespace).starts(with: "//TX".utf8) }
}

/// The text of an object that may have changed since it was read.
enum MapTextState: Sendable {
    /// The object is new, and has no text yet.
    case new

    /// The text says what the object is.
    case current(MapText)

    /// The object has changed. The text is what it was, and the new text is written in its style.
    case outdated(MapText)

    /// The text, whether it is current or not.
    var text: MapText? {
        switch self {
        case .new: nil
        case .current(let text), .outdated(let text): text
        }
    }

    /// Records that the object has changed.
    mutating func invalidate() {
        if case .current(let text) = self { self = .outdated(text) }
    }

    /// Changes the text, if there is one, and leaves it as current as it was.
    ///
    /// - Parameter change: Returns the new text.
    mutating func replaceText(_ change: (MapText) -> MapText) {
        switch self {
        case .new: break
        case .current(let text): self = .current(change(text))
        case .outdated(let text): self = .outdated(change(text))
        }
    }
}
