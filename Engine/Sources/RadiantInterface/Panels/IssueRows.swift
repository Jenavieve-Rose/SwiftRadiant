// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The issues of the map, in the Map panel.
struct IssueRows: View {
    /// The window's model.
    let model: MapWindowModel

    /// The map as it is drawn.
    let scene: MapScene

    /// Which row is the current one.
    @Bindable var panels: PanelState

    /// The height of all rows, as long texts take more than one line, or `nil` before it is known.
    @State private var rowsHeight: CGFloat?

    /// Whether the rows have the keys.
    @FocusState private var hasKeys: Bool

    var body: some View {
        let list = scene.issues
        if list.rows.isEmpty {
            Text(list.isReady ? "No issues found." : "Looking for issues…")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
        }
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(list.rows) { row in
                        IssueRow(
                            row: row, model: model, scene: scene, panels: panels,
                            hasKeys: hasKeys && row.id == panels.currentIssue)
                    }
                }
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    rowsHeight = $0
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: rowsHeight ?? CGFloat(list.rows.count) * MapRow.height)
            .focusable()
            .focused($hasKeys)
            .focusEffectDisabled()
            .onKeyPress(phases: [.down, .repeat], action: press)
            .onChange(of: panels.currentIssue) { _, row in if let row { reader.scrollTo(row) } }
        }
        // A task runs once the rows are in the window; before that they can't get the keys.
        .task(id: panels.wantsIssues) {
            guard panels.wantsIssues else { return }
            hasKeys = true
            panels.wantsIssues = false
        }
        if list.ignoredCount > 0 {
            HStack {
                Text("\(list.ignoredCount) ignored")
                Spacer()
                Button("Show") { list.showIgnored() }
                    .buttonStyle(PanelRowStyle())
                    .accessibilityLabel("Show ignored issues")
            }
            .padding(.leading, 8)
        }
    }

    /// Answers a key while the rows have the keys.
    ///
    /// - Parameter press: The key.
    /// - Returns: Whether it meant something here.
    private func press(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .downArrow: model.showIssue(by: 1)
        case .upArrow: model.showIssue(by: -1)
        case .rightArrow: panels.setOpen(true, in: scene.issues)
        case .leftArrow: panels.setOpen(false, in: scene.issues)
        case .return: model.zoomToSelection()
        case .escape: model.focusMap()
        default: return .ignored
        }
        return .handled
    }
}

/// A kind of issue, or one issue, in the Map panel.
private struct IssueRow: View {
    /// What the row shows.
    let row: IssueList.Row

    /// The window's model.
    let model: MapWindowModel

    /// The map as it is drawn.
    let scene: MapScene

    /// Which row is the current one.
    let panels: PanelState

    /// Whether the arrow keys start from this row now.
    let hasKeys: Bool

    /// Whether the pointer is over the row.
    @State private var isUnderPointer = false

    var body: some View {
        let isCurrent = panels.currentIssue == row.id
        HStack(spacing: 6) {
            if let isOpen = row.isOpen {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: 14)
                    .accessibilityHidden(true)
                Text(row.title).fontWeight(.medium).lineLimit(1).layoutPriority(1)
            } else {
                // The place in a script and what is wrong there are both needed, so nothing is cut out of the middle.
                Text(row.title).lineLimit(3).fixedSize(horizontal: false, vertical: true).padding(.leading, 20)
            }
            Spacer(minLength: 4)
            if canFix, isUnderPointer || isCurrent {
                Button(fixTitle) { fix() }.buttonStyle(PanelRowStyle(isChosen: true, height: 20)).fixedSize()
            }
            if let count = row.count { Text(count, format: .number).font(.callout).monospacedDigit() }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .frame(minHeight: MapRow.height)
        .background(
            Color.primary.opacity(isCurrent && row.issue != nil ? 0.24 : isUnderPointer ? 0.1 : 0),
            in: .rect(cornerRadius: GlassMetrics.rowCorner)
        )
        .overlay {
            if hasKeys {
                RoundedRectangle(cornerRadius: GlassMetrics.rowCorner).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .contentShape(.rect)
        .onHover { isUnderPointer = $0 }
        .onTapGesture { choose() }
        .help(row.issue == nil ? row.kind.help : "\(row.title)\n\(row.kind.help)")
        .contextMenu { commands }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.title)
        .accessibilityValue(
            row.count.map { Text("\($0) issues, \(row.isOpen == true ? "open" : "closed")") } ?? Text("")
        )
        .accessibilityHint(row.kind.help)
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose() }
        .accessibilityActions { commands }
    }

    /// What can be done with the issue, or with all of the kind.
    @ViewBuilder private var commands: some View {
        if canFix { Button(fixTitle) { fix() } }
        if let issue = row.issue {
            Button("Ignore") { scene.issues.ignore(issue) }
        } else {
            Button("Ignore All") { scene.issues.ignore(row.kind) }
        }
    }

    /// Whether there is something to repair.
    private var canFix: Bool { row.issue?.hasFix ?? (row.kind.fixTitle != nil) }

    /// The title of the button that repairs it.
    private var fixTitle: String {
        let title = row.kind.fixTitle ?? ""
        return row.issue == nil ? "\(title) All" : title
    }

    /// Repairs the issue, or all of the kind.
    private func fix() { model.fix(row) }

    /// Goes to the issue, or opens or closes the kind.
    private func choose() {
        if row.issue == nil {
            panels.currentIssue = row.id
            scene.issues.setOpen(row.isOpen != true, row.kind)
        } else {
            model.show(row)
        }
        model.focusMap()
    }
}
