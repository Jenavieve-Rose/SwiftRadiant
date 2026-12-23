// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import SwiftUI

/// The pill at the top left: the window's three buttons, the map's name and its game.
struct NamePill: View {
    /// The map.
    let session: EditorSession

    /// Whether the window fills the screen, where it has no buttons.
    let isFullScreen: Bool

    /// Opens files and folders in the Finder.
    @Environment(\.openURL) private var openURL

    /// The map's name.
    private var name: String { session.fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled" }

    var body: some View {
        Pill {
            Color.clear.frame(width: isFullScreen ? 0 : WindowChrome.buttonsWidth, height: 1)
            Menu {
                Button("Show in Finder", systemImage: "folder") {
                    if let url = session.fileURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
                .disabled(session.fileURL == nil)
            } label: {
                HStack(spacing: 6) {
                    // One text, as VoiceOver would find a button for each of two.
                    Text("\(Text(name).fontWeight(.semibold))  \(Text(session.profile.shortName))")
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).accessibilityHidden(
                        true)
                }
            }
            .pillMenu()
            .accessibilityLabel("\(name), \(session.profile.name)")
        }
        .gesture(WindowDragGesture())
    }
}

/// The long pill at the top: the editing tools and the grid.
struct ToolPill: View {
    /// How the map is seen.
    @Bindable var state: ViewState

    var body: some View {
        Pill {
            Button("Select", systemImage: "cursorarrow") {}
                .labelStyle(.iconOnly)
                .buttonStyle(PillButtonStyle(isOn: true))
                .help("Select: click an object, or click again for what is behind it. Shift adds to the selection.")
                .accessibilityAddTraits(.isSelected)
            PillDivider()
            Menu {
                Picker("Grid Size", selection: $state.gridStep) {
                    ForEach(ViewState.gridSteps, id: \.self) { Text($0, format: .number).tag($0) }
                }
                .pickerStyle(.inline)
                Divider()
                Toggle("Show Grid", isOn: $state.showsGrid)
            } label: {
                PillMenuLabel(title: state.gridStep.formatted(), systemImage: "number")
            }
            .pillMenu()
            .help("Grid size, in units")
            .accessibilityLabel("Grid size")
            .accessibilityValue(state.gridStep.formatted())
        }
    }
}

/// The pill at the top right: opens and closes the panels.
struct PanelPill: View {
    /// Which panels are open.
    @Bindable var panels: PanelState

    var body: some View {
        Pill {
            button("Map", systemImage: "square.3.layers.3d", isOn: $panels.showsMap)
            button("Inspector", systemImage: "slider.horizontal.3", isOn: $panels.showsInspector)
        }
    }

    /// Makes a button that opens a panel.
    ///
    /// - Parameters:
    ///   - title: The panel's name.
    ///   - systemImage: Its symbol.
    ///   - isOn: Whether the panel is open.
    /// - Returns: The button.
    private func button(_ title: LocalizedStringKey, systemImage: String, isOn: Binding<Bool>) -> some View {
        Button(title, systemImage: systemImage) { withAnimation { isOn.wrappedValue.toggle() } }
            .labelStyle(.iconOnly)
            .buttonStyle(PillButtonStyle(isOn: isOn.wrappedValue))
            .help(title)
            .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }
}

/// The pill in a view's corner: which side it shows, how it draws faces, and one view or four.
struct ViewPill: View {
    /// How the map is seen.
    @Bindable var state: ViewState

    /// The view's position in ``ViewState/kinds``.
    let index: Int

    /// Whether the pill has the button for one view or four.
    let hasArrangement: Bool

    var body: some View {
        Pill {
            Menu {
                Picker("View", selection: $state.kinds[index]) {
                    ForEach(ViewKind.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                PillMenuLabel(title: state.kinds[index].title, systemImage: "video.fill")
            }
            .pillMenu()
            .accessibilityLabel("View")
            .accessibilityValue(state.kinds[index].title)
            if state.kinds[index] == .perspective {
                PillDivider()
                Menu {
                    Picker("Shading", selection: $state.faceStyle) {
                        ForEach(FaceStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    PillMenuLabel(title: state.faceStyle.title)
                }
                .pillMenu()
                .accessibilityLabel("Shading")
                .accessibilityValue(state.faceStyle.title)
            }
            if hasArrangement {
                PillDivider()
                Button("Four Views", systemImage: "square.grid.2x2") {
                    state.arrangement = state.arrangement == .four ? .one : .four
                }
                .labelStyle(.iconOnly)
                .buttonStyle(PillButtonStyle(isOn: state.arrangement == .four))
                .help("One view or four")
                .accessibilityAddTraits(state.arrangement == .four ? .isSelected : [])
            }
        }
    }
}

/// The pill at the bottom: what is selected and how large it is, or how far the textures are.
struct StatusPill: View {
    /// The map.
    let map: MapWindowModel.OpenMap

    var body: some View {
        if let problem = map.scene.problem {
            text("The map can’t be drawn. \(problem)")
        } else if let progress = map.scene.progress {
            Pill {
                ProgressView().controlSize(.small).padding(.leading, 12)
                Text(progress.total == 0 ? "Reading the map" : "Textures: \(progress.done) of \(progress.total)")
                    .monospacedDigit()
                    .padding(.trailing, 14)
            }
        } else if !map.session.selection.isEmpty {
            text("**\(SelectionFacts(map.session).title)**  \(size)")
        }
    }

    /// The size of what is selected.
    private var size: String {
        let box = map.scene.selectionBox
        guard !box.isEmpty else { return "" }
        return (0..<3).map { box.size[$0].formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) }
            .joined(separator: " × ")
    }

    /// Makes a pill with text.
    ///
    /// - Parameter text: The text.
    /// - Returns: The pill.
    private func text(_ text: LocalizedStringKey) -> some View {
        Pill { Text(text).monospacedDigit().padding(.horizontal, 14) }
    }
}

extension FaceStyle {
    /// The name in the menus.
    var title: String {
        switch self {
        case .textured: "Textured"
        case .flat: "Flat"
        case .wireframe: "Wireframe"
        }
    }
}
