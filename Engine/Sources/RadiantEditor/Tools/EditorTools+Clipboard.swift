// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Map_ExportSelected and Map_ImportBuffer, id's q3radiant/MAP.CPP; Select_NudgePartial, id's
// q3radiant/SELECT.CPP
import RadiantFoundation
import RadiantGeometry
public import RadiantMap

/// Why a text can't be pasted into a map.
public enum PasteError: Error, Equatable, CustomStringConvertible {
    /// The text has no brush, patch or entity.
    case noObjects

    /// The objects are in another format than the map.
    case otherFormat

    /// The map can't hold one of the objects.
    case unusable

    /// What is wrong, in a sentence.
    public var description: String {
        switch self {
        case .noObjects: "The copied text has no map objects."
        case .otherFormat: "The copied objects place their textures in another format than this map."
        case .unusable: "This map can’t hold one of the copied objects."
        }
    }
}

/// Copying, pasting, duplicating and nudging what is selected.
///
/// What is copied is the text of a small map, so that other editors can read it and theirs can be pasted here.
extension EditorTools {
    /// Returns what is selected as the text of a map.
    ///
    /// - Returns: The text, or `nil` when nothing is selected that can be copied.
    public func copiedText() -> String? {
        let document = session.document
        let bodies = document.bodies(of: units.folded(session.selection))
        guard !bodies.primitives.isEmpty || !bodies.entities.isEmpty,
            let excerpt = try? document.excerpt(primitives: bodies.primitives, entities: bodies.entities)
        else { return nil }
        return String(gameBytes: excerpt.bytes)
    }

    /// Removes what is selected and returns its text.
    ///
    /// - Returns: The text, or `nil` when nothing is selected that can be copied, and nothing changes.
    public func cutText() -> String? {
        cancel()
        guard let text = copiedText() else { return nil }
        let selection = session.selection
        do {
            try session.edit("Cut") { document throws(MapEditError) in try document.remove(selection) }
        } catch { return nil }
        return text
    }

    /// Adds the objects of a text and selects them.
    ///
    /// - Parameters:
    ///   - text: The text of a map, or of brushes and patches alone.
    ///   - center: Where the middle of the objects goes, or `nil` to leave them where they were.
    ///   - grid: The grid's step, onto which they move.
    /// - Throws: ``PasteError`` when there is nothing to paste, or the map can't hold it. The map stays as it is then.
    public func paste(_ text: String, around center: MapPoint? = nil, grid: Int = 1) throws(PasteError) {
        cancel()
        let format = session.document.format
        guard
            let copied = try? MapDocument(
                bytes: Self.wrapped(text).gameBytes, file: "clipboard", dialect: session.document.dialect),
            copied.entities.contains(where: { $0.className != "worldspawn" || !$0.primitives.isEmpty })
        else { throw .noObjects }
        let hasFaces = copied.entities.contains { !$0.brushes.isEmpty }
        if hasFaces, copied.format != format { throw .otherFormat }
        var added: Set<MapDocument.ObjectID> = []
        session.beginPreview()
        session.preview { document, selection throws(MapEditError) in
            added = try document.add(contentsOf: copied, into: groupForNew(in: &document))
            selection = added
            return true
        }
        guard !added.isEmpty else {
            session.cancelPreview()
            throw .unusable
        }
        if let center {
            let box = session.document.box(of: added)
            if !box.isEmpty {
                let corner = center - box.size / 2
                let step = Double(max(1, grid))
                let goal = (corner / step).rounded(.toNearestOrAwayFromZero) * step
                let move = MapTransform.move(by: goal - box.minimum)
                let locks = locksTextures
                session.preview { document, selection throws(MapEditError) in
                    selection = try document.add(contentsOf: copied, into: groupForNew(in: &document))
                    return try document.transform(selection, by: move, locksTextures: locks)
                }
            }
        }
        session.endPreview("Paste")
    }

    /// Adds copies of what is selected, beside it, and selects them.
    ///
    /// - Parameter offset: How far from the originals.
    public func duplicate(by offset: MapPoint) { apply(.move(by: offset), named: "Duplicate", copies: true) }

    /// Moves what is selected a step, or the corners that are chosen.
    ///
    /// - Parameter offset: How far.
    public func nudge(by offset: MapPoint) {
        if chosenHandles.isEmpty { apply(.move(by: offset), named: "Move") } else { moveChosenCorners(by: offset) }
    }

    /// Removes what is selected.
    ///
    /// - Returns: `false` when it can't be removed, as the world can't, or while corners of it are chosen, which would
    ///   be meant then. Nothing changes.
    @discardableResult
    public func deleteSelection() -> Bool {
        let selection = session.selection
        guard !selection.isEmpty else { return true }
        guard chosenHandles.isEmpty else { return false }
        do {
            try session.edit("Delete") { document throws(MapEditError) in try document.remove(selection) }
            return true
        } catch {
            return false
        }
    }

    /// Moves what is selected so that its box begins at a number.
    ///
    /// The number is that of the whole selection, so all of it moves, also while corners are chosen.
    ///
    /// - Parameters:
    ///   - axis: The number's axis.
    ///   - value: The number.
    ///   - box: The box around the selection, or around the point that is meant.
    public func setPosition(_ axis: MapAxis, to value: Double, of box: MapBox) {
        guard !box.isEmpty else { return }
        var offset = MapPoint.zero
        offset[axis.rawValue] = value - box.minimum[axis.rawValue]
        if offset != .zero { apply(.move(by: offset), named: "Move") }
    }

    /// Stretches what is selected to a size.
    ///
    /// The side with the lower number stays.
    ///
    /// - Parameters:
    ///   - axis: The size's axis.
    ///   - value: The size. One of 0 or less changes nothing.
    ///   - box: The box around the selection.
    public func setSize(_ axis: MapAxis, to value: Double, of box: MapBox) {
        guard !box.isEmpty, value > 0 else { return }
        let old = box.size[axis.rawValue]
        guard old > 0, old != value else { return }
        var factors = SIMD3<Double>.one
        factors[axis.rawValue] = value / old
        apply(.scale(by: factors, about: box.minimum), named: "Resize")
    }

    /// Puts a world around brushes that have no entity around them.
    ///
    /// - Parameter text: The text.
    /// - Returns: The text of a map.
    private static func wrapped(_ text: String) -> String {
        let lines = text.split(whereSeparator: \.isNewline).filter { !$0.drop(while: \.isWhitespace).hasPrefix("//") }
        let words = lines.lazy.joined(separator: " ").prefix(200).drop(while: \.isWhitespace)
        guard words.first == "{" else { return text }
        let second = words.dropFirst().drop(while: \.isWhitespace).first
        // In an entity a key, another block or its end comes next, and in a brush a face or a word such as `patchDef2`.
        guard let second, second == "(" || second.isLetter else { return text }
        return "{\n\"classname\" \"worldspawn\"\n\(text)\n}\n"
    }
}

extension MapDocument {
    /// Returns the box around some objects.
    ///
    /// - Parameter ids: The objects. An entity stands for its brushes, or without any for its place.
    /// - Returns: The box, or an empty one.
    fileprivate func box(of ids: Set<ObjectID>) -> MapBox {
        let bodies = bodies(of: ids)
        var box = MapBox.empty
        for entity in entities {
            if bodies.entities.contains(entity.id), entity.primitives.isEmpty, let origin = entity.origin {
                box.insert(MapBox(minimum: origin, maximum: origin))
            }
            for primitive in entity.primitives where bodies.primitives.contains(primitive.id) {
                switch primitive {
                case .brush(let brush): box.insert(BrushShape(brush, dialect: dialect).box)
                case .patch(let patch): box.insert(PatchShape(patch.shape).box)
                case .unknown: break
                }
            }
        }
        return box
    }

    /// Moves, turns or stretches objects.
    ///
    /// - Parameters:
    ///   - selection: The objects.
    ///   - change: The change.
    ///   - locksTextures: Whether textures stay in place.
    /// - Returns: `false` when an object can't be changed that way.
    /// - Throws: ``MapEditError`` for an object that the map can't hold.
    fileprivate mutating func transform(
        _ selection: Set<ObjectID>, by change: MapTransform, locksTextures: Bool
    ) throws(MapEditError) -> Bool {
        var walls: [EditorTools.SlidingWall] = []
        return try transform(selection, by: change, locksTextures: locksTextures, sliding: &walls)
    }
}
