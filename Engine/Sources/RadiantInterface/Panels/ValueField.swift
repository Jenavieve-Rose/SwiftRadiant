// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// A field for a value that takes effect with Return, Tab or a click elsewhere.
struct ValueField: View {
    /// What stands before the value.
    var symbol = ""

    /// The value's name for VoiceOver.
    let name: Text

    /// The value, which is empty when there is none, or several.
    let value: String

    /// What an empty field shows.
    var prompt = ""

    /// How far an arrow key changes a number, or `nil` when the value isn't one.
    ///
    /// Shift makes it ten times as far.
    var step: Double?

    /// What the arrow keys start from in an empty field.
    var start: Double?

    /// The side the text is on.
    var alignment = TextAlignment.trailing

    /// Called with what was typed.
    let onCommit: (String) -> Void

    /// What is typed.
    @State private var text = ""

    /// Whether the field has the keys.
    @FocusState private var isFocused: Bool

    /// The window's panels, which know the field that is being changed.
    @Environment(PanelState.self) private var panels: PanelState?

    var body: some View {
        HStack(spacing: 4) {
            if !symbol.isEmpty { Text(symbol).font(.caption).accessibilityHidden(true) }
            TextField(text: $text, prompt: Text(prompt).foregroundStyle(.primary.opacity(0.75))) { name }
                .textFieldStyle(.plain)
                .multilineTextAlignment(alignment)
                .monospacedDigit()
                .labelsHidden()
                .focused($isFocused)
                .accessibilityLabel(name)
                .onSubmit(commit)
                .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat], action: nudge)
                .onKeyPress(.escape) {
                    text = value
                    isFocused = false
                    return .handled
                }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(Color.primary.opacity(0.1), in: .rect(cornerRadius: GlassMetrics.rowCorner))
        .onChange(of: value, initial: true) { text = value }
        .onChange(of: [text, value]) { noteEdit() }
        .onChange(of: isFocused) { if !isFocused { commit() } }
    }

    /// Tells the window whether there is something to take over.
    private func noteEdit() {
        if text != value { panels?.unfinishedEdit = { commit() } } else { panels?.unfinishedEdit = nil }
    }

    /// Hands over what was typed.
    private func commit() {
        guard text != value else { return }
        panels?.unfinishedEdit = nil
        onCommit(text)
        // The change may be refused or rounded, and then the value stays or comes back another.
        text = value
    }

    /// Changes a number a step.
    ///
    /// - Parameter press: The arrow key.
    /// - Returns: Whether there was a number to change.
    private func nudge(_ press: KeyPress) -> KeyPress.Result {
        guard let step, let number = NumberField.number(text) ?? (text.isEmpty ? start : nil) else { return .ignored }
        let size = press.modifiers.contains(.shift) ? step * 10 : step
        // The next press may come before the view has caught up with the new number.
        text = NumberField.text(number + (press.key == .upArrow ? size : -size))
        onCommit(text)
        return .handled
    }
}

/// A field for a number.
struct NumberField: View {
    /// What stands before the number.
    let symbol: String

    /// The number's name for VoiceOver.
    let name: LocalizedStringKey

    /// The number, or `nil` when there is none, or several.
    let value: Double?

    /// What an empty field shows.
    var prompt = "Mixed"

    /// How far an arrow key changes the number.
    var step = 1.0

    /// Whether emptying the field takes the number away.
    var canBeEmpty = false

    /// Called with a new number.
    let onChange: (Double?) -> Void

    var body: some View {
        ValueField(symbol: symbol, name: Text(name), value: Self.text(value), prompt: prompt, step: step) { typed in
            if let number = Self.number(typed) {
                onChange(number)
            } else if canBeEmpty, typed.trimmingCharacters(in: .whitespaces).isEmpty {
                onChange(nil)
            }
        }
    }

    /// Writes a number as it is typed.
    ///
    /// - Parameter value: The number.
    /// - Returns: The text, which is empty without a number.
    static func text(_ value: Double?) -> String {
        value.map { ($0 + 0).formatted(.number.precision(.fractionLength(0...4)).grouping(.never)) } ?? ""
    }

    /// Reads what was typed, with a point or the user's own decimal sign.
    ///
    /// - Parameter text: The text.
    /// - Returns: The number, or `nil` when it isn't one.
    static func number(_ text: String) -> Double? {
        let text = text.trimmingCharacters(in: .whitespaces)
        let number = Double(text) ?? (try? Double(text, format: .number))
        return number.flatMap { $0.isFinite && abs($0) < 1_000_000 ? $0 : nil }
    }
}

/// A checkbox for a flag of several objects, with a dash when they differ.
struct FlagToggle: View {
    /// The flag's name.
    let name: String

    /// What it does.
    let help: String

    /// What the objects have.
    let value: Answer<Bool>

    /// Called with what all of them are to have.
    let onChange: (Bool) -> Void

    var body: some View {
        // Two sources that differ make the dash.
        let values = value.value.map { [$0] } ?? [true, false]
        let sources = values.enumerated().map { index, value in
            Binding {
                value
            } set: {
                // The checkbox sets every source, and one change is enough.
                if index == 0 { onChange($0) }
            }
        }
        Toggle(name, sources: sources, isOn: \.self).toggleStyle(.checkbox).help(help)
    }
}
