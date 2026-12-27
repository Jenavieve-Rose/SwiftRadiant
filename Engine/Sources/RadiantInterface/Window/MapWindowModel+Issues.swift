// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGeometry

/// Going through the issues, and repairing them.
extension MapWindowModel {
    /// Opens the list of issues, and gives it the keys.
    func showIssues() {
        panels.showsMap = true
        panels.mapSubject = .issues
        panels.wantsIssues = true
    }

    /// Makes a row the current one, and goes to its issue.
    ///
    /// - Parameter row: The row. One of a kind only becomes the current one.
    func show(_ row: IssueList.Row) {
        panels.currentIssue = row.id
        guard let issue = row.issue, let scene = map?.scene else { return }
        if issue.kind == .leak { return goToLeak() }
        panels.finishEditing()
        scene.tools.show(issue)
        // What is in a hidden layer can't be selected, but its place can be looked at.
        let box = scene.box(of: Set(issue.objects))
        guard !box.isEmpty, let viewport else { return }
        state.look(at: box, in: viewport.bounds.size)
        viewport.wake()
    }

    /// Goes some rows on in the list of issues.
    ///
    /// - Parameter steps: How many rows down, or up when negative; it stops at the first and the last row.
    func showIssue(by steps: Int) {
        guard let rows = map?.scene.issues.rows, !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.id == panels.currentIssue }
        show(rows[current.map { min(max($0 + steps, 0), rows.count - 1) } ?? 0])
    }

    /// Goes to the next issue, or the one before, passing over the kinds and opening them.
    ///
    /// - Parameter steps: 1 for the next, or -1 for the one before.
    func goToIssue(_ steps: Int) {
        guard let list = map?.scene.issues else { return }
        showIssues()
        for kind in list.rows.map(\.kind) where list.issues(of: kind).count > 0 { list.setOpen(true, kind) }
        let rows = list.rows.filter { $0.issue != nil }
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.id == panels.currentIssue }
        let next = current.map { ($0 + steps + rows.count) % rows.count } ?? (steps > 0 ? 0 : rows.count - 1)
        show(rows[next])
    }

    /// The current row of the list, or `nil`.
    var currentIssueRow: IssueList.Row? { map?.scene.issues.rows.first { $0.id == panels.currentIssue } }

    /// Repairs a row's issue, or all issues of a kind.
    ///
    /// - Parameter row: The row.
    func fix(_ row: IssueList.Row) {
        guard let scene = map?.scene else { return }
        panels.finishEditing()
        scene.fix(row.issue.map { [$0] } ?? scene.issues.issues(of: row.kind))
        focusMap()
    }
}
