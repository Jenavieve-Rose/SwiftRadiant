// SPDX-License-Identifier: GPL-2.0-or-later
public import Observation

/// The issues of an open map as the Map panel lists them: by kind, the worst first, without those that are ignored.
///
/// What is ignored and which kinds are open stays as long as the map is open. None of it is part of the map.
///
/// ```swift
/// list.update(await checker.check(document, facts: facts))
/// for row in list.rows { print(row.title) }
/// ```
@MainActor
@Observable
public final class IssueList {
    /// A line of the list: a kind, or an issue under it.
    public struct Row: Identifiable, Equatable, Sendable {
        /// What a row stands for.
        public enum ID: Hashable, Sendable {
            /// All issues of a kind.
            case kind(MapIssue.Kind)

            /// One issue.
            case issue(MapIssue.ID)
        }

        /// What the row stands for.
        public let id: ID

        /// The kind.
        public let kind: MapIssue.Kind

        /// The issue, or `nil` in a kind's row.
        public let issue: MapIssue?

        /// The kind's name, or what is wrong.
        public let title: String

        /// How many issues of the kind there are, or `nil` in an issue's row.
        public let count: Int?

        /// Whether the kind's issues are shown, or `nil` in an issue's row.
        public let isOpen: Bool?
    }

    /// The most issues of a kind that are shown before someone opens it.
    private static let mostShown = 20

    /// All issues that were found.
    private var found: [MapIssue] = []

    /// The issues that aren't shown.
    private var ignored: Set<MapIssue.ID> = []

    /// The kinds that aren't shown.
    private var ignoredKinds: Set<MapIssue.Kind> = []

    /// The kinds that were opened or closed by hand.
    private var opened: [MapIssue.Kind: Bool] = [:]

    /// The issues that are shown, by kind.
    private var shown: [MapIssue.Kind: [MapIssue]] = [:]

    /// The lines of the list, from top to bottom.
    public private(set) var rows: [Row] = []

    /// A Boolean value that indicates whether the map has been looked at.
    public private(set) var isReady = false

    /// The number of the map's version that was looked at last, as in ``EditorSession/settledVersion``.
    @ObservationIgnored public private(set) var version: Int?

    /// The issues to repair once the list is of the newest map, if they are still there.
    @ObservationIgnored public var awaited: Set<MapIssue.ID> = []

    /// How many issues there are, without the ignored ones.
    public private(set) var count = 0

    /// How many issues are ignored.
    public var ignoredCount: Int { found.count - count }

    /// Creates a list of a map that hasn't been looked at.
    public init() {}

    /// Returns the issues of a kind that aren't ignored.
    ///
    /// - Parameter kind: The kind.
    /// - Returns: The issues, in the map's order.
    public func issues(of kind: MapIssue.Kind) -> [MapIssue] { shown[kind] ?? [] }

    /// Returns those of some issues that are still there, whether they are ignored or not.
    ///
    /// - Parameter ids: What tells the issues from the others.
    /// - Returns: The issues as they were found last.
    public func issues(withIDs ids: Set<MapIssue.ID>) -> [MapIssue] { found.filter { ids.contains($0.id) } }

    /// Shows what was found.
    ///
    /// - Parameters:
    ///   - issues: All issues of the map.
    ///   - version: The number of the map's version that they were found in.
    public func update(_ issues: [MapIssue], version: Int? = nil) {
        self.version = version
        guard !isReady || issues != found else { return }
        isReady = true
        found = issues
        list()
    }

    /// Shows or hides the issues of a kind.
    ///
    /// - Parameters:
    ///   - isOpen: Whether they are shown.
    ///   - kind: The kind.
    public func setOpen(_ isOpen: Bool, _ kind: MapIssue.Kind) {
        opened[kind] = isOpen
        list()
    }

    /// Leaves an issue out, as long as the map is open.
    ///
    /// - Parameter issue: The issue.
    public func ignore(_ issue: MapIssue) {
        ignored.insert(issue.id)
        list()
    }

    /// Leaves all issues of a kind out, as long as the map is open.
    ///
    /// - Parameter kind: The kind.
    public func ignore(_ kind: MapIssue.Kind) {
        ignoredKinds.insert(kind)
        list()
    }

    /// Shows again what was ignored.
    public func showIgnored() {
        (ignored, ignoredKinds) = ([], [])
        list()
    }

    /// Makes the rows.
    private func list() {
        let kept = found.filter { !ignoredKinds.contains($0.kind) && !ignored.contains($0.id) }
        shown = Dictionary(grouping: kept, by: \.kind)
        count = kept.count
        rows = shown.sorted { $0.key < $1.key }.flatMap { kind, issues in
            let isOpen = opened[kind] ?? (issues.count <= Self.mostShown)
            let head = Row(
                id: .kind(kind), kind: kind, issue: nil, title: kind.title, count: issues.count, isOpen: isOpen)
            guard isOpen else { return [head] }
            return [head]
                + issues.map { issue in
                    Row(id: .issue(issue.id), kind: kind, issue: issue, title: issue.text, count: nil, isOpen: nil)
                }
        }
    }
}
