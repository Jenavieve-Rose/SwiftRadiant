// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantCompile
import RadiantEditor
import RadiantGames
import SwiftUI

/// The panel that compiles the map: the settings, each stage with its progress, and what the compiler said.
struct CompilePanel: View {
    /// The panel's width.
    nonisolated static let width: CGFloat = 320

    /// The window's state.
    let model: MapWindowModel

    /// The open map.
    let map: MapWindowModel.OpenMap

    /// The panels.
    let panels: PanelState

    var body: some View {
        GlassPanel(kind: .compile) {
            panels.showsCompile = false
        } content: {
            if compile.isAvailable {
                SettingsRow(compile: compile)
                FittingScrollView {
                    VStack(spacing: 4) {
                        ForEach(compile.profile.stages, id: \.kind) { StageBox(stage: $0, compile: compile) }
                        messages
                    }
                }
                buttons
            } else {
                Text("SwiftRadiant can’t compile maps for \(compile.profile.name) yet.")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
        }
        .onChange(of: compile.settings) { _, settings in
            if let file = map.session.fileURL { model.library.compiles[settingsOf: file] = settings }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Compile")
    }

    /// The map's compiles.
    private var compile: CompileModel { map.compile }

    /// What the compiler said.
    @ViewBuilder private var messages: some View {
        if !compile.messages.isEmpty || compile.outcome == .stopped {
            Text("Messages")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.leading, .top], 8)
            ForEach(compile.messages) { message in MessageRow(message: message) { model.show(message) } }
            if compile.outcome == .stopped { note("Stopped. The game’s maps folder is unchanged.") }
        }
        if map.link.state == .following { note("The running game follows your changes to entities.") }
        if map.link.needsNewGame {
            note("Play again to see all your changes in the game.")
        } else if map.link.state == .off, compile.outcome == .finished,
            compile.compiledVersion != map.session.settledVersion
        {
            note("The map was changed since.")
        }
    }

    /// The buttons that start a compile and the game, or stop the compile.
    private var buttons: some View {
        HStack {
            if compile.isRunning {
                Button("Stop", systemImage: "stop.fill") { compile.stop() }
                Toggle("Play when done", isOn: playsWhenDone).toggleStyle(.checkbox).disabled(compile.isPlaying)
            } else {
                Button("Compile", systemImage: "hammer.fill") { Task { await model.compile() } }
                    .buttonStyle(.borderedProminent)
                Button("Play", systemImage: "play.fill") { Task { await model.play() } }
                    .help("Compile the map if it changed, and start the game in it")
                    .disabled(compile.isPlaying)
            }
            Spacer()
        }
        .padding([.horizontal, .top], 8)
        .padding(.bottom, 4)
    }

    /// Whether the map is played after the compile, which Play has settled when the compile is its own.
    private var playsWhenDone: Binding<Bool> {
        Binding {
            compile.playsWhenDone || compile.isPlaying
        } set: {
            compile.playsWhenDone = $0
        }
    }

    /// Makes a line of text in the list.
    ///
    /// - Parameter text: The words.
    /// - Returns: The line.
    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 4)
    }
}

/// The choice between the sets of options.
private struct SettingsRow: View {
    /// The map's compiles.
    @Bindable var compile: CompileModel

    var body: some View {
        Picker("Settings", selection: $compile.settings.choice) {
            Text("Quick").tag(CompileSettings.Choice.quick)
            Text("Final").tag(CompileSettings.Choice.final)
            Text("Custom").tag(CompileSettings.Choice.custom)
        }
        .fixedSize()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .help(
            """
            Quick saves time and leaves too much visible. Final does everything the original compiler does. \
            Custom keeps your own options for this map.
            """)
    }
}

/// A stage: how far it is, and its options.
private struct StageBox: View {
    /// The stage.
    let stage: CompileStage

    /// The map's compiles.
    let compile: CompileModel

    /// Whether the options are open.
    @State private var isOpen = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                isOpen.toggle()
            } label: {
                HStack(spacing: 6) {
                    symbol.frame(width: 18)
                    Text(stage.title).fontWeight(.semibold)
                    Spacer()
                    status.monospacedDigit()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
            }
            .buttonStyle(PanelRowStyle())
            .accessibilityLabel(stage.title)
            .accessibilityValue(status)
            .accessibilityHint(isOpen ? "Hides the options" : "Shows the options")
            if case .running(let fraction) = state {
                ProgressView(value: fraction).padding([.horizontal, .bottom], 8).accessibilityHidden(true)
            }
            if isOpen {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(stage.options) { OptionRow(option: $0, stage: stage.kind, compile: compile) }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
        }
        .background(Color.primary.opacity(0.08), in: .rect(cornerRadius: GlassMetrics.rowCorner))
    }

    /// Where the stage is.
    private var state: CompileModel.StageState? { compile.stages[stage.kind] }

    /// A picture of it.
    @ViewBuilder private var symbol: some View {
        switch state {
        case .finished: Image(systemName: "checkmark.circle")
        case .running: Image(systemName: "arrow.trianglehead.2.clockwise")
        case .skipped: Image(systemName: "minus.circle")
        case .ended: Image(systemName: "xmark.circle")
        case .waiting, nil: Image(systemName: "circle.dotted")
        }
    }

    /// The words for it.
    private var status: Text {
        switch state {
        case .finished(let time): Text(verbatim: time.stageText)
        case .running(let fraction): Text(fraction, format: .percent.precision(.fractionLength(0)))
        case .waiting: Text("Waiting")
        case .skipped: Text("Skipped")
        case .ended: Text("Not finished")
        case nil: Text(verbatim: "")
        }
    }
}

extension Duration {
    /// How long a stage took, in words: minutes and seconds, or that it was less than a second.
    var stageText: String {
        let format = UnitsFormatStyle.units(
            allowed: [.minutes, .seconds], width: .narrow, fractionalPart: .hide(rounded: .toNearestOrAwayFromZero))
        return self < .seconds(1) ? "< \(Duration.seconds(1).formatted(format))" : formatted(format)
    }
}

/// One option of a stage.
private struct OptionRow: View {
    /// The option.
    let option: CompileOption

    /// Its stage.
    let stage: CompileStage.Kind

    /// The map's compiles.
    let compile: CompileModel

    var body: some View {
        Group {
            switch option.kind {
            case .toggle: Toggle(option.title, isOn: isOn).toggleStyle(.checkbox)
            case .number(let number):
                LabeledContent(option.title) {
                    ValueField(name: Text(option.title), value: NumberField.text(value(of: number)), step: 1) {
                        set($0, of: number)
                    }
                    .frame(width: 72)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(option.help)
    }

    /// What the settings say about the option.
    private var choice: StageSettings.Value? {
        compile.settings.value(for: option.flag, of: stage, in: compile.profile)
    }

    /// Whether the option is on.
    private var isOn: Binding<Bool> {
        Binding {
            choice == .on
        } set: {
            compile.settings.set($0 ? .on : nil, for: option.flag, of: stage, in: compile.profile)
        }
    }

    /// Returns the option's number.
    ///
    /// - Parameter number: What the option takes.
    /// - Returns: The number.
    private func value(of number: CompileOption.Number) -> Double {
        if case .number(let value) = choice { value } else { number.standard }
    }

    /// Changes the option's number, which stays in its range.
    ///
    /// - Parameters:
    ///   - text: What was typed. Anything but a number changes nothing.
    ///   - number: What the option takes.
    private func set(_ text: String, of number: CompileOption.Number) {
        guard let typed = NumberField.number(text) else { return }
        let value = min(max(typed, number.range.lowerBound), number.range.upperBound)
        guard value != self.value(of: number) else { return }
        compile.settings.set(
            value == number.standard ? nil : .number(value), for: option.flag, of: stage, in: compile.profile)
    }
}

/// Something the compiler said, which selects what it is about.
private struct MessageRow: View {
    /// The message.
    let message: CompileModel.Message

    /// Selects it.
    let choose: () -> Void

    var body: some View {
        if message.subject == nil {
            label.padding(8).accessibilityElement(children: .combine)
        } else {
            Button(action: choose) { label }
                .buttonStyle(PanelRowStyle(height: nil))
                .help(message.subject == .leak ? "Go to the leak" : "Select it in the map")
        }
    }

    /// The picture and the words.
    private var label: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Group {
                if message.isGood {
                    Image(systemName: "checkmark.circle")
                } else if message.subject == .leak {
                    Image(ownImage: "leak")
                } else {
                    Image(systemName: "exclamationmark.triangle")
                }
            }
            .frame(width: 18)
            Text(message.text).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
