// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantEntities
import RadiantMap
import SwiftUI

/// The keys and flags of the selected entities, or of the world, to change.
struct EntityDetails: View {
    /// How many keys are shown at first, unless more of them have a value.
    private static let usualCount = 8

    /// What is known about the entities.
    let facts: EntityFacts

    /// The map's tools.
    let tools: EditorTools

    /// Gives the keys to the map, so that a target can be clicked there.
    let focusMap: () -> Void

    /// Whether the keys without a value are shown too.
    @State private var showsAll = false

    /// Why a new key wasn't added.
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Keys").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Spacer()
                if usual.count < facts.rows.count {
                    Button(showsAll ? "Show Fewer" : "Show \(facts.rows.count - usual.count) More") {
                        showsAll.toggle()
                    }
                    .buttonStyle(.link)
                }
            }
            ForEach(showsAll ? facts.rows : usual) { row in
                KeyRow(row: row, ids: facts.ids, tools: tools, focusMap: focusMap)
            }
            ValueField(name: Text("New key"), value: "", prompt: "Add a key", alignment: .leading, onCommit: add)
                .help("Type the name of a key that isn’t in the list, and press Return")
            if let problem { Text(problem).font(.callout) }
        }
        if !facts.flags.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Options").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                ForEach(facts.flags) { row in
                    FlagToggle(name: row.flag.name, help: row.flag.help, value: row.value) {
                        tools.setSpawnFlag(row.flag.bit, isOn: $0, of: facts.ids)
                    }
                }
            }
        }
    }

    /// The keys that have a value, and the first others of the class.
    private var usual: [EntityFacts.Row] {
        var room = Self.usualCount - facts.rows.count(where: \.isSet)
        return facts.rows.filter { row in
            if row.isSet { return true }
            room -= 1
            return room >= 0
        }
    }

    /// Adds a key without a value, which gets a row to type it into.
    ///
    /// - Parameter name: The key.
    private func add(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let known = ["classname", "spawnflags"] + facts.rows.filter(\.isSet).map(\.key.name)
        guard !known.contains(where: { $0.lowercased() == name.lowercased() }) else {
            problem = "It has the key “\(name)” already."
            return
        }
        problem = tools.set(name, to: "", of: facts.ids)
    }
}

extension EditorTools {
    /// Sets a key of some entities.
    ///
    /// - Parameters:
    ///   - key: The key.
    ///   - value: The value, or `nil` to take the key away.
    ///   - ids: The entities.
    /// - Returns: Why it can't be, in a sentence, or `nil`.
    fileprivate func set(_ key: String, to value: String?, of ids: Set<MapDocument.ObjectID>) -> String? {
        do {
            try setKey(key, to: value, of: ids)
            return nil
        } catch {
            return error.description
        }
    }
}

/// A key with the control that fits its value.
private struct KeyRow: View {
    /// What a list of choices can have chosen.
    private enum Chosen: Hashable {
        /// Nothing, so that the game's own value counts.
        case none

        /// A value.
        case value(String)

        /// Different values.
        case mixed

        /// A value that isn't in the list, which is to be typed.
        case other
    }

    /// The width of the keys' names.
    private static let nameWidth: CGFloat = 104

    /// The key and what the entities have.
    let row: EntityFacts.Row

    /// The entities.
    let ids: Set<MapDocument.ObjectID>

    /// The map's tools.
    let tools: EditorTools

    /// Gives the keys to the map.
    let focusMap: () -> Void

    /// Why the value wasn't changed.
    @State private var problem: String?

    /// Whether a value is typed although there is a list.
    @State private var isTyping = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(row.key.title)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: Self.nameWidth, alignment: .leading)
                    .contentShape(.rect)
                    .help(help)
                    .accessibilityHidden(true)
                if row.key.choices.isEmpty || isTyping { field } else { choices }
                accessory
            }
            .contextMenu {
                Button("Remove Key", systemImage: "minus.circle") { set("") }.disabled(!row.isSet)
            }
            if let problem { Text(problem).font(.callout) }
        }
    }

    /// The key's name in the map, if it has another for people, and what it does.
    private var help: String {
        let name = row.key.title == row.key.name ? row.key.title : "\(row.key.title) (\(row.key.name))"
        return row.key.help.isEmpty ? name : "\(name): \(row.key.help)"
    }

    /// What all the entities have, or an empty text.
    private var value: String { (row.value.value ?? nil) ?? "" }

    /// The field to type a value into.
    private var field: some View {
        let isNumber = row.key.kind == .integer || row.key.kind == .decimal || NumberField.number(value) != nil
        return ValueField(
            name: Text(row.key.title), value: value, prompt: row.value == .mixed ? "Mixed" : row.key.standard,
            step: isNumber ? 1 : nil, start: NumberField.number(row.key.standard), onCommit: set)
    }

    /// The list of the values to choose from.
    private var choices: some View {
        Picker(row.key.title, selection: chosen) {
            let standard = row.key.choices.first { $0.value == row.key.standard }?.title ?? row.key.standard
            Text(standard.isEmpty ? "Not Set" : "Default (\(standard))").tag(Chosen.none)
            if row.value == .mixed { Text("Mixed").tag(Chosen.mixed) }
            ForEach(row.key.choices, id: \.self) { Text($0.title).tag(Chosen.value($0.value)) }
            if !value.isEmpty, !row.key.choices.contains(where: { $0.value == value }) {
                Text(value).tag(Chosen.value(value))
            }
            Divider()
            Text("Other…").tag(Chosen.other)
        }
        .labelsHidden()
        .frame(maxWidth: .infinity)
    }

    /// What is chosen in the list.
    private var chosen: Binding<Chosen> {
        Binding {
            switch row.value {
            case .mixed: .mixed
            case .same(let value): value.map(Chosen.value) ?? .none
            }
        } set: { chosen in
            switch chosen {
            case .none: set("")
            case .value(let value): set(value)
            case .mixed: break
            case .other: isTyping = true
            }
        }
    }

    /// What helps to fill the field, by the kind of value.
    @ViewBuilder private var accessory: some View {
        switch row.key.kind {
        case .target:
            Menu("Choose a target", systemImage: "scope") {
                Button("Pick in the Map", systemImage: "cursorarrow.rays") {
                    tools.beginConnecting(key: row.key.name)
                    focusMap()
                }
                .disabled(!tools.canConnect)
                Divider()
                TargetNames(session: tools.session, onChoose: set)
            }
            .labelStyle(.iconOnly)
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .frame(minWidth: 24, minHeight: 24)
            .help("Pick the entity in the map, or choose its name")
        case .color:
            ColorKeyWell(name: row.key.title, text: value.isEmpty ? row.key.standard : value, onChange: set)
        case .text, .integer, .decimal, .choices, .targetName, .model, .sound: EmptyView()
        }
    }

    /// Changes the value.
    ///
    /// - Parameter text: The value, or an empty text to take the key away.
    private func set(_ text: String) {
        problem = tools.set(row.key.name, to: text.isEmpty ? nil : text, of: ids)
        if text.isEmpty { isTyping = false }
    }
}

/// The names in the map that a target can have.
private struct TargetNames: View {
    /// The map.
    let session: EditorSession

    /// Called with a name.
    let onChoose: (String) -> Void

    var body: some View {
        ForEach(session.document.targetNames, id: \.self) { name in Button(name) { onChoose(name) } }
    }
}
