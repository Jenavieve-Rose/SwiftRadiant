// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantGeometry
public import RadiantMap
import RadiantScripts

/// Looks for issues in a map, and after an edit only in what changed.
///
/// What a brush looks like by itself is worked out once, on several processors, and kept. What depends on the rest of
/// the map, such as whether a target is there, is looked at each time.
///
/// ```swift
/// var checker = IssueChecker()
/// let issues = await checker.check(session.settledDocument, facts: facts)
/// ```
public struct IssueChecker: Sendable {
    /// What is known about each brush and patch.
    private var records: [MapDocument.ObjectID: Record] = [:]

    /// The scripts of the map, which are read once.
    var scripts: (checker: ScriptChecker, revision: Int)?

    /// How many brushes and patches the last check had to look at.
    private(set) var checkedCount = 0

    /// Creates a checker that knows nothing yet.
    public init() {}

    /// Looks for issues.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - facts: What the game has, and what the editor noticed.
    /// - Returns: The issues, the worst kind first, and those of a kind in the map's order.
    @concurrent
    public mutating func check(_ document: MapDocument, facts: IssueFacts) async -> [MapIssue] {
        await learn(document)
        var issues = shapeIssues(of: document)
        issues += textureIssues(of: document, facts: facts)
        issues += Self.entityIssues(of: document, facts: facts)
        if let source = facts.scripts { issues += scriptIssues(of: document, facts: source) }
        // The order of equal ones must stay.
        return issues.enumerated().sorted { ($0.element.kind, $0.offset) < ($1.element.kind, $1.offset) }
            .map(\.element)
    }

    /// Works out what isn't known yet about the brushes and patches, and forgets those that are gone.
    ///
    /// - Parameter document: The map.
    private mutating func learn(_ document: MapDocument) async {
        var changed: [MapDocument.Primitive] = []
        var kept: [MapDocument.ObjectID: Record] = [:]
        kept.reserveCapacity(records.count)
        for entity in document.entities {
            for primitive in entity.primitives {
                if let record = records[primitive.id], record.isOf(primitive) {
                    kept[primitive.id] = record
                } else {
                    changed.append(primitive)
                }
            }
        }
        let dialect = document.dialect
        let parts = ParallelStage.ranges(count: changed.count, size: 64).map { changed[$0] }
        let made = await ParallelStage.map(parts, isParallel: true) { part in
            part.map { ($0.id, Record($0, dialect: dialect)) }
        }
        for (id, record) in made.joined() { kept[id] = record }
        records = kept
        checkedCount = changed.count
    }

    /// Returns the issues of brushes and patches by themselves, and those that are there twice.
    ///
    /// - Parameter document: The map.
    /// - Returns: The issues.
    private func shapeIssues(of document: MapDocument) -> [MapIssue] {
        /// A shape in an entity.
        struct Place: Hashable {
            let signature: Int
            let owner: MapDocument.ObjectID?
        }
        var issues: [MapIssue] = []
        var known: [Place: MapDocument.ObjectID] = [:]
        known.reserveCapacity(records.count)
        let untouchable = document.untouchableObjects
        let world = document.world?.id
        for entity in document.entities {
            let owner = entity.isContainer || entity.id == world ? nil : entity.id
            for primitive in entity.primitives {
                guard let record = records[primitive.id] else { continue }
                if record.isUnbuildable {
                    let text =
                        if case .patch(let patch) = primitive {
                            "A patch of \(patch.shape.width) × \(patch.shape.height) points"
                        } else {
                            "Its walls enclose nothing"
                        }
                    issues.append(MapIssue(.unbuildable, of: primitive.id, text: text))
                    continue
                }
                if let moved = record.moved {
                    let distance = moved.distance.formatted(.number.precision(.fractionLength(0...2)))
                    let walls = moved.count == 1 ? "A wall moves" : "\(moved.count) walls move up to"
                    let text = "\(walls) \(distance) \(distance == "1" ? "unit" : "units")"
                    issues.append(MapIssue(.movedWall, of: primitive.id, text: text))
                }
                guard let signature = record.signature else { continue }
                let place = Place(signature: signature, owner: owner)
                guard let first = known[place] else {
                    known[place] = primitive.id
                    continue
                }
                // The one that can be seen and changed stays.
                let firstGoes = untouchable.contains(first) && !untouchable.contains(primitive.id)
                if firstGoes { known[place] = primitive.id }
                let isBrush = if case .brush = primitive { true } else { false }
                issues.append(
                    MapIssue(
                        .duplicate, of: firstGoes ? first : primitive.id,
                        needsMapper: records[first]?.flags != record.flags,
                        text: isBrush ? "The same brush twice" : "The same patch twice"))
            }
        }
        return issues
    }

    /// Returns the textures that the game doesn't have, those that slid, and what is wrong in their shaders.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - facts: What the game has, and what the editor noticed.
    /// - Returns: The issues.
    private func textureIssues(of document: MapDocument, facts: IssueFacts) -> [MapIssue] {
        guard !facts.missingTextures.isEmpty || !facts.slidWalls.isEmpty || !facts.shaderProblems.isEmpty else {
            return []
        }
        var shaders = SharedIssues(.shaderProblem)
        var names: [String: String] = [:]
        var users: [String: [MapDocument.ObjectID]] = [:]
        var order: [String] = []
        let slid = Dictionary(grouping: facts.slidWalls, by: \.key.brush)
        var issues: [MapIssue] = []
        for primitive in document.entities.lazy.flatMap(\.primitives) {
            for (small, name) in records[primitive.id]?.textures ?? [] where facts.missingTextures.contains(small) {
                if names.updateValue(names[small] ?? name, forKey: small) == nil { order.append(small) }
                users[small, default: []].append(primitive.id)
            }
            for (small, _) in records[primitive.id]?.textures ?? [] {
                for problem in facts.shaderProblems[small] ?? [] { shaders.add(problem, primitive.id) }
            }
            guard let walls = slid[primitive.id], case .brush(let brush) = primitive else { continue }
            for (id, face) in walls.sorted(by: { $0.key.index < $1.key.index })
            where brush.faces.indices.contains(id.index) && brush.faces[id.index].hasPlacement(of: face) {
                issues.append(MapIssue(.slidTexture, of: brush.id, face: id.index, text: face.texture))
            }
        }
        return issues + shaders.issues
            + order.map { small in
                MapIssue(.missingTexture, named: small, objects: users[small] ?? [], text: names[small] ?? small)
            }
    }
}

extension IssueChecker {
    /// What is known about a brush or a patch by itself.
    private struct Record: Sendable {
        /// The brush or patch.
        let primitive: MapDocument.Primitive

        /// Whether its walls enclose nothing, or it is a curve with a wrong number of points.
        let isUnbuildable: Bool

        /// How far the compiler moves its walls, or `nil` when it doesn't.
        let moved: MovedWalls?

        /// A number that only the same shape with the same textures has, or `nil` when there is no shape.
        let signature: Int?

        /// A number for what its walls do in the game besides being there, such as being detail.
        let flags: Int

        /// Its textures, each once: the name in small letters, and as the map has it.
        let textures: [(small: String, name: String)]

        /// Looks at a brush or a patch.
        ///
        /// - Parameters:
        ///   - primitive: The brush or patch.
        ///   - dialect: How the map's game reads the numbers.
        init(_ primitive: MapDocument.Primitive, dialect: MapDialect) {
            self.primitive = primitive
            var names: [String] = []
            switch primitive {
            case .brush(let brush):
                let shape = BrushShape(brush, dialect: dialect)
                isUnbuildable = shape.problem != nil
                moved = isUnbuildable ? nil : brush.wallsMoved(byCompilerOf: dialect)
                // The order of the walls doesn't matter, so their numbers are added.
                signature = shape.faces.reduce(0) { sum, face in
                    var hasher = Hasher()
                    hasher.combine((face.plane.normal * 4096).rounded(.toNearestOrAwayFromZero))
                    hasher.combine((face.plane.distance * 16).rounded())
                    hasher.combine(brush.faces[face.index].texture)
                    return sum &+ hasher.finalize()
                }
                flags = shape.faces.reduce(0) { sum, face in
                    var hasher = Hasher()
                    hasher.combine((face.plane.normal * 4096).rounded(.toNearestOrAwayFromZero))
                    hasher.combine(brush.faces[face.index].flags)
                    hasher.combine(brush.faces[face.index].settings)
                    return sum &+ hasher.finalize()
                }
                for face in brush.faces where !names.contains(face.texture) { names.append(face.texture) }
            case .patch(let patch):
                (isUnbuildable, moved) = (!patch.shape.hasProperSize, nil)
                flags = patch.shape.flags.hashValue ^ patch.shape.settings.hashValue
                var hasher = Hasher()
                hasher.combine(patch.shape.texture)
                hasher.combine(patch.shape.width)
                for column in patch.shape.columns { for point in column { hasher.combine(point.position) } }
                signature = hasher.finalize()
                names = [patch.shape.texture]
            case .unknown:
                (isUnbuildable, moved, signature, flags) = (false, nil, nil, 0)
            }
            textures = names.map { ($0.lowercased().replacing("\\", with: "/"), $0) }
        }

        /// Returns `true` if the record is certainly of a brush or patch as it is now; otherwise, `false`.
        ///
        /// - Parameter other: The brush or patch.
        /// - Returns: `true` if nothing changed.
        func isOf(_ other: MapDocument.Primitive) -> Bool {
            switch (primitive, other) {
            case (.brush(let first), .brush(let second)): first.faces.isTriviallyIdentical(to: second.faces)
            case (.patch(let first), .patch(let second)):
                first.shape.columns.isTriviallyIdentical(to: second.shape.columns)
                    && first.shape.texture == second.shape.texture && first.shape.flags == second.shape.flags
                    && first.shape.settings == second.shape.settings
            case (.unknown, .unknown): true
            default: false
            }
        }
    }
}

extension MapDocument.Face {
    /// Returns `true` if the face is where another is, with its texture laid the same way; otherwise, `false`.
    ///
    /// - Parameter other: The other face.
    /// - Returns: `true` if neither the wall nor its texture moved.
    func hasPlacement(of other: MapDocument.Face) -> Bool {
        points == other.points && projection == other.projection && texture == other.texture
    }
}
