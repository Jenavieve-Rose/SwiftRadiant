// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// A game's textures, entities, models or sounds as the browser lists them: by group, by a search, or by where they were used.
///
/// ```swift
/// let catalog = BrowserCatalog(files: library.names)
/// catalog.names(in: .group("temple"))
/// catalog.names(in: .all, search: "wall moss")
/// ```
public struct BrowserCatalog: Sendable {
    /// One of the browser's lists.
    public enum Section: Hashable, Sendable {
        /// What was chosen last.
        case recent

        /// What the open map has.
        case map

        /// Everything the game has.
        case all

        /// What belongs together by name.
        case group(String)
    }

    /// The smallest group of entities or models.
    ///
    /// Smaller ones are listed together.
    private static let smallestGroup = 3

    /// The group of what has too few of its kind.
    public static let otherGroup = "other"

    /// The names in order.
    public let names: [String]

    /// The groups in order.
    public let groups: [String]

    /// The names in each group.
    private let members: [String: [String]]

    /// What a search looks through for each name, in small letters.
    private let texts: [String]

    /// Sorts a game's textures or sounds by their folders.
    ///
    /// - Parameter names: The names in small letters and in order.
    public init(files names: [String]) {
        self.init(names, texts: names) { name in
            guard let slash = name.firstIndex(of: "/"), slash != name.startIndex else { return nil }
            return String(name[..<slash])
        }
    }

    /// Sorts a game's entities or models by the first word of their names, or by their folders.
    ///
    /// - Parameters:
    ///   - names: The names in order.
    ///   - help: What else a search looks through, by name.
    public init(entities names: [String], help: [String: String] = [:]) {
        let group = { (name: String) in
            String(name.lowercased().prefix { $0 != "_" && $0 != "/" && $0 != "." })
        }
        let counts = names.reduce(into: [:]) { $0[group($1), default: 0] += 1 }
        self.init(names, texts: names.map { "\($0) \(help[$0] ?? "")".lowercased() }) { name in
            let group = group(name)
            return counts[group, default: 0] < Self.smallestGroup ? Self.otherGroup : group
        }
    }

    /// Sorts names into groups.
    ///
    /// - Parameters:
    ///   - names: The names in order.
    ///   - texts: What a search looks through for each.
    ///   - group: Returns a name's group, or `nil` when it is only listed with all.
    private init(_ names: [String], texts: [String], group: (String) -> String?) {
        self.names = names
        self.texts = texts
        members = Dictionary(grouping: names.filter { group($0) != nil }) { group($0) ?? "" }
        // What doesn't belong together comes last.
        groups = members.keys.sorted { ($0 == Self.otherGroup ? 1 : 0, $0) < ($1 == Self.otherGroup ? 1 : 0, $1) }
    }

    /// Returns the names in a list.
    ///
    /// - Parameters:
    ///   - section: The list.
    ///   - search: Words that a name must have. With any, the whole game is searched, whichever list is open.
    ///   - recent: What was chosen last.
    ///   - used: What the open map has.
    /// - Returns: The names.
    public func names(
        in section: Section, search: String = "", recent: [String] = [], used: [String] = []
    ) -> [String] {
        let words = search.lowercased().split(separator: " ")
        guard words.isEmpty else {
            return zip(names, texts).filter { _, text in words.allSatisfy { text.contains($0) } }.map(\.0)
        }
        switch section {
        case .recent: return recent
        case .map: return used
        case .all: return names
        case .group(let group): return members[group] ?? []
        }
    }
}

extension MapDocument {
    /// The names of the textures on the map's faces and patches, each once and as the game's files spell it.
    public var textureNames: [String] {
        var names: Set<String> = []
        for primitive in entities.lazy.flatMap(\.primitives) {
            names.formUnion(primitive.textures)
        }
        return Set(names.map(EditorTools.plainName)).sorted()
    }

    /// The classes of the map's entities, each once, without the world, layers and groups.
    public var classNames: [String] {
        Set(entities.lazy.filter { !$0.isContainer && $0.id != world?.id }.map(\.className)).filter { !$0.isEmpty }
            .sorted { $0.lowercased() < $1.lowercased() }
    }
}
