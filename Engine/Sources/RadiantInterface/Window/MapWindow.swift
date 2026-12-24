// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGames
public import SwiftUI
import UniformTypeIdentifiers

/// A window of the editor: the map fills it, and everything else floats over the map on glass.
///
/// ```swift
/// WindowGroup(for: URL.self) { $url in MapWindow(url: $url, library: library) }
///     .windowToolbarStyle(.unified)
/// ```
public struct MapWindow: View {
    /// The identifier of the group of map windows.
    public static let id = "map"

    /// The map's file, or `nil` for a new map.
    @Binding private var url: URL?

    /// The window's model.
    @State private var model: MapWindowModel

    /// Opens another map in a window of its own.
    @Environment(\.openWindow) private var openWindow

    /// Closes the welcome window.
    @Environment(\.dismissWindow) private var dismissWindow

    /// Creates a window.
    ///
    /// - Parameters:
    ///   - url: The map's file, or `nil` for a new map.
    ///   - library: The games that are set up.
    public init(url: Binding<URL?>, library: GameLibrary) {
        _url = url
        _model = State(initialValue: MapWindowModel(library: library))
    }

    /// The views with the controls and panels over them.
    public var body: some View {
        @Bindable var model = model
        content
            .background {
                WindowChrome(model: model, isEdited: model.map?.session.needsSaving ?? false)
            }
            // The map shows through behind the toolbar, whose glass keeps its items readable.
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            // Always dark, as Apple allows where a picture fills the window: a map is mostly dark, and the text on clear
            // glass doesn't change with what is behind it.
            .preferredColorScheme(.dark)
            .frame(minWidth: 960, minHeight: 600)
            .focusedSceneValue(model)
            .navigationTitle(title)
            .task(id: url) {
                await model.open(url)
                if model.map != nil { dismissWindow(id: WelcomeWindow.id) }
            }
            .onChange(of: model.wantedURL) { _, wanted in
                if let wanted { url = wanted }
            }
            .fileImporter(isPresented: $model.isChoosingFile, allowedContentTypes: [.mapFile]) { result in
                if case .success(let file) = result { open(file) }
            }
            .onOpenURL { open($0) }
            .alert(
                model.saveProblem?.title ?? "", isPresented: hasSaveProblem, presenting: model.saveProblem
            ) { problem in
                actions(for: problem)
            } message: {
                Text($0.message)
            }
            .alert("The Objects Can’t Be Pasted", isPresented: hasPasteProblem, presenting: model.pasteProblem) { _ in
            } message: {
                Text($0)
            }
    }

    /// The map, or why there is none, over black.
    private var content: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch model.phase {
            case .open(let map):
                EditorView(model: model, map: map)
                    // Another map in this window is another view, with its own layer to draw into.
                    .id(ObjectIdentifier(map.scene))
            case .empty, .opening: ProgressView()
            case .failed(let reason):
                ContentUnavailableView(
                    "The Map Can’t Be Opened", systemImage: "exclamationmark.triangle", description: Text(reason))
            }
        }
    }

    /// Returns the buttons of the alert about saving.
    ///
    /// - Parameter problem: Why the map wasn't saved.
    /// - Returns: The buttons, or none for the system's own.
    @ViewBuilder
    private func actions(for problem: SaveProblem) -> some View {
        if case .changedOnDisk(let file) = problem {
            Button("Save Anyway", role: .destructive) {
                Task { await model.save(to: file, replacingOtherChanges: true) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Opens a map in a window of its own.
    ///
    /// - Parameter file: The map's file.
    private func open(_ file: URL) { Task { await openWindow(map: file, library: library) } }

    /// The games that are set up.
    private var library: GameLibrary { model.library }

    /// The window's name, in the title bar, the Window menu and Mission Control.
    private var title: String {
        let file = model.map.map(\.session.fileURL) ?? url
        return file?.deletingPathExtension().lastPathComponent ?? "Untitled"
    }

    /// Whether the alert about pasting is open.
    private var hasPasteProblem: Binding<Bool> {
        Binding {
            model.pasteProblem != nil
        } set: {
            if !$0 { model.pasteProblem = nil }
        }
    }

    /// Whether the alert about saving is open.
    private var hasSaveProblem: Binding<Bool> {
        Binding {
            model.saveProblem != nil
        } set: {
            if !$0 { model.saveProblem = nil }
        }
    }
}
