// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantMap

/// The walls whose texture slid while a map was open, through later changes, Undo and Redo.
///
/// Nothing in a map tells that a texture isn't where it was. So the editor notes it when it happens. A wall that is moved
/// afterwards keeps its note, and one whose texture is placed again loses it.
///
/// ```swift
/// memory.follow(session.settledDocument, version: session.settledVersion, slid: tools.slidingWalls)
/// let walls = memory.walls
/// ```
struct SlidWallMemory {
    /// What is known about a wall from a version of the map on.
    private struct Note {
        /// The version's number.
        let version: Int

        /// The wall as it was then, or `nil` when its texture was placed again.
        let face: MapDocument.Face?
    }

    /// The notes on each wall, the oldest first.
    private var notes: [MapFaceID: [Note]] = [:]

    /// The version of the map that was looked at last.
    private var version = 0

    /// The newest version that was ever looked at.
    private var newest = 0

    /// The walls whose texture slid, as they are in the version that was looked at last.
    var walls: [MapFaceID: MapDocument.Face] {
        notes.compactMapValues { notes in notes.last { $0.version <= version }?.face }
    }

    /// Goes on to a version of the map.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - version: Its number. Undo and Redo go back to versions with the numbers they had.
    ///   - slid: The walls whose texture slid in the change that made the version.
    mutating func follow(_ document: MapDocument, version: Int, slid: [EditorTools.SlidingWall]?) {
        guard version != self.version else { return }
        defer { (self.version, newest) = (version, max(version, newest)) }
        // An older version, or one that is made again, has its notes.
        guard version > newest else { return }
        // What was undone before this change can't come back.
        for id in notes.keys { notes[id]?.removeAll { $0.version > self.version } }
        notes = notes.filter { !$0.value.isEmpty }
        let new = Dictionary(grouping: slid ?? [], by: \.brush).mapValues { Set($0.map(\.face)) }
        guard !notes.isEmpty || !new.isEmpty else { return }
        var brushes = Set(notes.keys.map(\.brush)).union(new.keys)
        for case .brush(let brush) in document.entities.lazy.flatMap(\.primitives) where brushes.remove(brush.id) != nil
        {
            for (index, face) in brush.faces.enumerated() {
                let id = MapFaceID(brush: brush.id, index: index)
                if new[brush.id]?.contains(index) == true {
                    notes[id, default: []].append(Note(version: version, face: face))
                } else if let old = notes[id]?.last?.face, !face.hasPlacement(of: old) {
                    let wasPlaced = face.points == old.points || face.texture != old.texture
                    notes[id]?.append(Note(version: version, face: wasPlaced ? nil : face))
                }
            }
        }
        for id in notes.keys where brushes.contains(id.brush) { notes[id]?.append(Note(version: version, face: nil)) }
    }

    /// Notes that textures were placed again, even if they were in the right place by chance.
    ///
    /// - Parameters:
    ///   - walls: The walls.
    ///   - version: The version of the map in which they are.
    mutating func settle(_ walls: Set<MapFaceID>, version: Int) {
        for id in walls where notes[id]?.last?.face != nil { notes[id]?.append(Note(version: version, face: nil)) }
    }
}
