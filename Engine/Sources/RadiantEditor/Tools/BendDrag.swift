// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Patch_BendToggle and Patch_BendHandleTAB, id's q3radiant/PMESH.CPP. id's editor asks for the row, the middle
// and the side one after the other; ours takes them from the curve and from where the pointer begins
public import RadiantGeometry
import RadiantMap

/// A drag that bends curves, worked out each time from how they were when it began.
struct BendDrag {
    /// The drag as a turn around the curves' middle.
    private var turn: TurnDrag

    /// The curves.
    private let patches: [MapDocument.Patch]

    /// The box around their points.
    private let box: MapBox

    /// The axis of their length.
    private let length: MapAxis

    /// Whether the end with the larger coordinate moves.
    private let movesHigh: Bool

    /// How far the end has turned, in degrees.
    private(set) var degrees = 0.0

    /// Begins a drag, or returns `nil` when the curves can't be bent around the axis, or the pointer isn't over the
    /// ring's plane.
    ///
    /// The end that is nearer to the pointer moves.
    ///
    /// - Parameters:
    ///   - axis: The axis to turn around.
    ///   - patches: The curves.
    ///   - place: The pointer.
    init?(_ axis: MapAxis, of patches: [MapDocument.Patch], at place: PointerPlace) {
        let box = Self.box(around: patches.map(\.shape))
        guard let length = Self.length(of: patches.map(\.shape), around: axis),
            let turn = TurnDrag(axis, of: box, at: place),
            let point = place.point(across: axis, at: turn.center[axis.rawValue])
        else { return nil }
        self.turn = turn
        self.patches = patches
        self.box = box
        self.length = length
        movesHigh = point[length.rawValue] >= turn.center[length.rawValue]
    }

    /// Follows the pointer.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - isFree: Whether it turns by any angle, and not in steps.
    mutating func move(to place: PointerPlace, isFree: Bool) {
        let most = PatchBend.largestAngle(along: length, around: turn.axis, of: box)
        degrees = min(max(turn.degrees(at: place, isFree: isFree), -most), most)
    }

    /// Works out the curves for how far the end has turned.
    ///
    /// - Returns: The curves by their identifiers.
    func bent() -> [MapDocument.ObjectID: MapPatch] {
        let bend = PatchBend(turn.axis, along: length, movesHigh: movesHigh, of: box, degrees: degrees)
        return Dictionary(uniqueKeysWithValues: patches.map { ($0.id, bend.bending($0.shape)) })
    }

    // MARK: Reading the curves

    /// Returns the box around some curves' points.
    ///
    /// - Parameter patches: The curves.
    /// - Returns: The box.
    static func box(around patches: [MapPatch]) -> MapBox {
        MapBox(containing: patches.lazy.flatMap { $0.columns.joined().map(\.position) })
    }

    /// Returns the axis along which curves are bent.
    ///
    /// - Parameters:
    ///   - patches: The curves.
    ///   - axis: The axis to turn around.
    /// - Returns: The one that a round curve goes along, or for flat curves the longer side. It is `nil` when that is
    ///   the axis to turn around, or the curves have no length.
    static func length(of patches: [MapPatch], around axis: MapAxis) -> MapAxis? {
        let box = box(around: patches)
        let others = MapAxis.allCases.filter { $0 != axis }
        let along =
            patches.lazy.compactMap(\.roundAxis).first
            ?? others.max { box.size[$0.rawValue] < box.size[$1.rawValue] }
        guard let along, along != axis, !box.isEmpty, box.size[along.rawValue] > 0 else { return nil }
        return along
    }
}

extension EditorTools {
    /// The axes that the selected curves can be bent around with the Bend tool.
    ///
    /// - Complexity: O(*n*) for the map's *n* primitives, once after each change.
    public var bendAxes: [MapAxis] {
        guard tool == .bend else { return [] }
        let key = CornerKey(version: session.version, selection: session.selection, isEdges: false)
        if let knownBend, isDragging || knownBend.key == key { return knownBend.axes }
        let patches = session.document.patches(of: session.selection).map(\.patch.shape).filter(\.hasProperSize)
        let axes =
            patches.isEmpty ? [] : MapAxis.allCases.filter { BendDrag.length(of: patches, around: $0) != nil }
        knownBend = (key, axes)
        return axes
    }

    /// Begins to bend the selected curves.
    ///
    /// - Parameters:
    ///   - axis: The axis to turn around, one of ``bendAxes``.
    ///   - place: The pointer. The end of the curves that is nearer to it moves, and the other one stays.
    public func beginBend(_ axis: MapAxis, at place: PointerPlace) {
        cancel()
        let patches = session.document.patches(of: session.selection).map(\.patch).filter(\.shape.hasProperSize)
        guard !patches.isEmpty, let drag = BendDrag(axis, of: patches, at: place) else { return }
        begin(.bend(drag))
    }

    /// Goes on with a bend.
    ///
    /// - Parameters:
    ///   - bend: The drag.
    ///   - place: The pointer.
    ///   - modifiers: The keys that are held.
    func follow(_ bend: BendDrag, to place: PointerPlace, modifiers: DragModifiers) {
        var bend = bend
        bend.move(to: place, isFree: modifiers.contains(.free))
        drag = .bend(bend)
        guard bend.degrees != 0 else { return session.resetPreview() }
        let bent = bend.bent()
        session.preview { document, _ throws(MapEditError) in
            try document.updatePrimitives(Set(bent.keys)) { primitive in
                if let shape = bent[primitive.id] { primitive.setShape(shape) }
            }
            return true
        }
    }
}
