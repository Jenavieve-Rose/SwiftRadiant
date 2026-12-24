// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The commands for issues, in the Edit menu.
struct IssueCommands: View {
    /// The model of the window in front.
    let model: MapWindowModel?

    var body: some View {
        let (list, row) = (model?.map?.scene.issues, model?.currentIssueRow)
        Menu("Issues") {
            Button("Show Issues") { model?.showIssues() }.keyboardShortcut("4", modifiers: [.command, .option])
            Button("Next Issue") { model?.goToIssue(1) }.disabled(list?.count ?? 0 == 0)
            Button("Previous Issue") { model?.goToIssue(-1) }.disabled(list?.count ?? 0 == 0)
            Divider()
            Button("Fix Issue") { if let row { model?.fix(row) } }.disabled(row?.issue?.hasFix != true)
            Button(row.map { "Fix All “\($0.kind.title)”" } ?? "Fix All of This Kind") {
                if let kind = list?.rows.first(where: { $0.id == row.map { .kind($0.kind) } }) { model?.fix(kind) }
            }
            .disabled(row?.kind.fixTitle == nil)
            Divider()
            Button("Ignore Issue") { if let issue = row?.issue { list?.ignore(issue) } }.disabled(row?.issue == nil)
            Button(row.map { "Ignore All “\($0.kind.title)”" } ?? "Ignore All of This Kind") {
                if let row { list?.ignore(row.kind) }
            }
            .disabled(row == nil)
            Button("Show Ignored Issues") { list?.showIgnored() }.disabled(list?.ignoredCount ?? 0 == 0)
        }
        .disabled(model?.map == nil)
    }
}
