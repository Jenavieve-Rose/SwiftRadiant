// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

/// Puts a map's texts together again, and makes those that are missing or out of date.
///
/// A changed object keeps its place and style. A new object is laid out like the last one of its kind before it,
/// or like the first one in the file when there is none before it.
struct MapDocumentWriter {
    /// The kinds of text, each with its own layout.
    private enum Kind: Int, CaseIterable {
        /// An entity's opening brace.
        case entity

        /// An entity's closing brace.
        case entityEnd

        /// A key and its value.
        case pair

        /// A brush's opening brace.
        case brush

        /// A brush's closing brace.
        case brushEnd

        /// The first face of a brush.
        case face

        /// A face after another one, whose lead ends that one's line.
        case nextFace

        /// A patch or an unknown block.
        case patch

        /// The word that numbers such objects in comments, or `nil` for a kind without numbers.
        var numberedName: String? {
            switch self {
            case .entity: "entity"
            case .brush, .patch: "brush"
            default: nil
            }
        }

        /// The kind whose layout serves when there is none of this kind.
        var substitute: Kind? {
            switch self {
            case .nextFace: .face
            case .patch: .brush
            default: nil
            }
        }
    }

    /// The file so far.
    private(set) var output: [UInt8] = []

    /// The last text of each kind that came from the file.
    private var models: [MapText?]

    /// The map.
    private let document: MapDocument

    /// Creates a writer.
    ///
    /// - Parameter document: The map.
    init(document: MapDocument) {
        self.document = document
        models = Self.firstTexts(in: document)
        output.reserveCapacity(1 << 16)
    }

    /// Writes an entity.
    ///
    /// - Parameters:
    ///   - entity: The entity.
    ///   - number: Its position in the file.
    mutating func write(_ entity: MapDocument.Entity, number: Int) {
        write(entity.opening, .entity, number: number, orElse: [.symbol("{")])
        var pairs = entity.pairs[...]
        for (index, primitive) in entity.primitives.enumerated() {
            while let pair = pairs.first, pair.primitivesBefore <= index { write(pairs.removeFirst()) }
            write(primitive, number: index)
        }
        for pair in pairs { write(pair) }
        write(entity.closing, .entityEnd, orElse: [.symbol("}")])
    }

    /// Writes a key and its value.
    ///
    /// - Parameter pair: The pair.
    private mutating func write(_ pair: MapDocument.Pair) {
        write(pair.state, .pair, words: pair.words)
    }

    /// Writes a brush, a patch or an unknown block.
    ///
    /// - Parameters:
    ///   - primitive: The primitive.
    ///   - number: Its position in its entity.
    private mutating func write(_ primitive: MapDocument.Primitive, number: Int) {
        switch primitive {
        case .patch(let patch): write(patch.state, .patch, number: number, words: patch.words)
        case .unknown(let block): write(block.text, .patch, number: number, orElse: [])
        case .brush(let brush):
            let isPrimitive = document.format == .brushPrimitives
            write(
                brush.opening, .brush, number: number,
                orElse: isPrimitive
                    ? [.symbol("{"), .lineBreak, .symbol("brushDef"), .lineBreak, .symbol("{")] : [.symbol("{")])
            for (index, face) in brush.faces.enumerated() {
                write(face.state, index == 0 ? .face : .nextFace, words: face.words)
            }
            write(
                brush.closing, .brushEnd,
                orElse: isPrimitive ? [.symbol("}"), .lineBreak, .symbol("}")] : [.symbol("}")])
        }
    }
}

extension MapDocumentWriter {
    /// Writes a text that never changes, such as a brace.
    ///
    /// - Parameters:
    ///   - text: The text from the file, or `nil` for a new object.
    ///   - kind: The kind of text.
    ///   - number: The object's number.
    ///   - words: The words of a new object.
    private mutating func write(_ text: MapText?, _ kind: Kind, number: Int = 0, orElse words: [MapWord]) {
        write(text.map(MapTextState.current) ?? .new, kind, number: number, words: words)
    }

    /// Writes an object.
    ///
    /// - Parameters:
    ///   - state: The object's text.
    ///   - kind: The kind of text.
    ///   - number: The object's number.
    ///   - words: The object's words, which are only made when they are needed.
    private mutating func write(
        _ state: MapTextState, _ kind: Kind, number: Int = 0, words: @autoclosure () -> [MapWord]
    ) {
        if case .current(let text) = state, text.hasLead {
            output += text.bytes
            models[kind.rawValue] = text
            return
        }
        let text = state.text
        output += text.flatMap { $0.hasLead ? Array($0.lead) : nil } ?? newLead(kind, number: number)
        if case .current(let text) = state {
            output += text.body
        } else {
            output += MapWordWriter.text(
                words(), like: text?.body ?? model(for: kind)?.body, lineBreak: document.lineBreak,
                comments: document.dialect.comments)
        }
        if let text { output += text.trail }
    }

    /// Returns the text that a new object is laid out like.
    ///
    /// - Parameter kind: The kind of object.
    /// - Returns: The text, or `nil` when the map has nothing of the kind.
    private func model(for kind: Kind) -> MapText? {
        models[kind.rawValue] ?? kind.substitute.flatMap { models[$0.rawValue] }
    }

    /// Returns what comes before a new object: a line break, with the spaces and the number that others have.
    ///
    /// - Parameters:
    ///   - kind: The kind of object.
    ///   - number: The object's number.
    /// - Returns: The text before the object.
    private func newLead(_ kind: Kind, number: Int) -> [UInt8] {
        let lineBreak = document.lineBreak
        let numbering = kind.numberedName.map { "// \($0) \(number)" }
        guard let model = model(for: kind) else {
            let start = output.isEmpty ? "" : lineBreak
            return (start + (numbering.map { $0 + lineBreak } ?? "")).gameBytes
        }
        let lines = model.lead.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
            .map { String(gameBytes: $0) }
        let isBlank = { (line: String) in line.gameBytes.allSatisfy(\.isGameWhitespace) }
        // The first piece ends the line of the object before, and the last one is this object's indentation.
        let ending = lines.count > 1 && isBlank(lines[0]) ? lines[0] + "\n" : lineBreak
        let indentation = lines.last.flatMap { isBlank($0) ? $0 : nil } ?? ""
        let hasNumbers = kind.numberedName.map { name in lines.contains { $0.contains("// \(name) ") } } ?? false
        let comment = hasNumbers ? (numbering ?? "") + lineBreak : ""
        return ((output.isEmpty ? "" : ending) + comment + indentation).gameBytes
    }

    /// Returns the first text of each kind in a map, for new objects with none before them.
    ///
    /// - Parameter document: The map.
    /// - Returns: The texts, by kind.
    private static func firstTexts(in document: MapDocument) -> [MapText?] {
        var texts = [MapText?](repeating: nil, count: Kind.allCases.count)
        func note(_ text: MapText?, _ kind: Kind) {
            if texts[kind.rawValue] == nil, let text, text.hasLead { texts[kind.rawValue] = text }
        }
        for entity in document.entities {
            note(entity.opening, .entity)
            note(entity.closing, .entityEnd)
            note(entity.pairs.first?.state.text, .pair)
            for primitive in entity.primitives where texts[Kind.nextFace.rawValue] == nil {
                guard case .brush(let brush) = primitive else { continue }
                note(brush.opening, .brush)
                note(brush.closing, .brushEnd)
                note(brush.faces.first?.state.text, .face)
                note(brush.faces.dropFirst().first?.state.text, .nextFace)
            }
            if texts[Kind.nextFace.rawValue] != nil, texts[Kind.pair.rawValue] != nil { break }
        }
        return texts
    }
}
