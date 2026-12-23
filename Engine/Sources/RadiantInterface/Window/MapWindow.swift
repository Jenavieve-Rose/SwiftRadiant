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

/// An open map with everything that floats over it.
private struct EditorView: View {
    /// The window's model.
    let model: MapWindowModel

    /// The map.
    let map: MapWindowModel.OpenMap

    /// Whether Reduce Motion is on.
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        GeometryReader { inside in
            // The map reaches under the toolbar.
            GeometryReader { geometry in
                // Overlays, as nothing over the map may change its size.
                ViewportView(model: model, scene: map.scene)
                    .overlay(alignment: .top) { ToolbarShade(height: inside.safeAreaInsets.top) }
                    .overlay(alignment: .topLeading) { ViewLabelsView(labels: model.labels) }
                    .overlay(alignment: .topLeading) {
                        GlassEffectContainer(spacing: 4) { viewControls(in: geometry.size) }
                    }
            }
            .ignoresSafeArea()
            GlassEffectContainer(spacing: 4) { floating }
        }
        .toolbar { EditorToolbar(scene: map.scene, tools: map.scene.tools, state: model.state, panels: panels) }
        .navigationSubtitle(map.session.profile.name)
        .sheet(isPresented: isReplacing) { ReplaceTextureSheet(tools: map.scene.tools) }
        .modifier(DocumentTitle(url: map.session.fileURL))
        .task { await map.scene.follow(files: map.files, addOn: map.addOn) }
        .task { await map.scene.followSelection() }
        .task { await keepFirstPicture() }
        .task { await measureIfAsked() }
    }

    /// Whether the sheet that replaces a texture is open.
    private var isReplacing: Binding<Bool> {
        Binding {
            panels.isReplacingTexture
        } set: {
            panels.isReplacingTexture = $0
        }
    }

    /// The panels, and the text at the window's bottom.
    private var floating: some View {
        ZStack {
            // One view has controls in the left corner only, four have them in both.
            StatusText(map: map)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: hasFourViews ? .bottom : .bottomTrailing)
            HStack(alignment: .top, spacing: GlassMetrics.spacing) {
                VStack(alignment: .leading, spacing: GlassMetrics.spacing) {
                    if panels.showsMap { MapPanel(model: model, session: map.session, panels: panels) }
                    Spacer(minLength: 0)
                    if panels.showsBrowser { BrowserPanel(model: model, scene: map.scene, panels: panels) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if panels.showsInspector { InspectorPanel(model: model, map: map, panels: panels) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            // The panels end above the controls in the lower corners.
            .padding(.bottom, GlassMetrics.controlHeight + GlassMetrics.spacing)
        }
        .environment(panels)
        .padding(GlassMetrics.inset)
        // However a panel is opened: with the toolbar, a menu or a key.
        .animation(
            reducesMotion ? nil : .default, value: [panels.showsMap, panels.showsInspector, panels.showsBrowser]
        )
    }

    /// Whether there are four views, and not one.
    private var hasFourViews: Bool { model.state.hasFourViews }

    /// Which panels are open.
    private var panels: PanelState { model.panels }

    /// Keeps a picture for the welcome window once the textures are there.
    private func keepFirstPicture() async {
        let isReady = Observations { [scene = map.scene] in scene.hasShapes && scene.progress == nil }
        for await isReady in isReady where isReady {
            await model.keepPicture()
            return
        }
    }

    /// The controls of each view, in the corner nearest the window's.
    ///
    /// - Parameter size: The window's size.
    /// - Returns: The controls.
    private func viewControls(in size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(model.state.frames(in: size), id: \.index) { index, frame in
                ViewControls(state: model.state, index: index, isFirst: frame.origin == .zero)
                    .padding(GlassMetrics.inset)
                    .padding(frame.minX == 0 ? .leading : .trailing, shift(ofControlsIn: frame, size: size))
                    .frame(
                        width: frame.width, height: frame.height,
                        alignment: frame.minX == 0 ? .bottomLeading : .bottomTrailing
                    )
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
    }

    /// Returns how far a view's controls move inwards to stay clear of a panel that covers its corner.
    ///
    /// - Parameters:
    ///   - frame: The view's frame.
    ///   - size: The window's size.
    /// - Returns: The distance. It is 0 in the window's lower corners, above which the panels end.
    private func shift(ofControlsIn frame: CGRect, size: CGSize) -> CGFloat {
        guard frame.maxY < size.height else { return 0 }
        let isCovered = frame.minX == 0 ? panels.showsMap : panels.showsInspector
        let width = frame.minX == 0 ? MapPanel.width : InspectorPanel.width
        return isCovered ? width + GlassMetrics.spacing : 0
    }

    /// Flies through the map and prints how smoothly it was drawn, when the app was started with
    /// `-MeasureDrawing SECONDS`, then quits.
    private func measureIfAsked() async {
        let seconds = UserDefaults.standard.double(forKey: "MeasureDrawing")
        guard seconds > 0 else { return }
        guard let flight = Flight(through: map.session.document, duration: seconds) else {
            print("Too few entities for a flight")
            NSApplication.shared.terminate(nil)
            return
        }
        if UserDefaults.standard.bool(forKey: "MeasureFourViews") { model.state.arrangement = .four }
        let start = ContinuousClock.now
        while map.scene.progress != nil || !map.scene.hasShapes {
            try? await Task.sleep(for: .milliseconds(20))
            if Task.isCancelled { return }
        }
        print(
            "Shapes and textures took \(start.duration(to: .now)), and were there at \(Date.now.timeIntervalSince1970)")
        try? await Task.sleep(for: .seconds(2))
        for count in [1, 100, 1_000] where UserDefaults.standard.bool(forKey: "MeasureDragging") {
            let report = await withCheckedContinuation { result in
                model.viewport?.trial = DragTrial(count: count, in: map.scene) { result.resume(returning: $0) }
            }
            print(report)
        }
        model.viewport?.start(flight) { report in
            print(report)
            NSApplication.shared.terminate(nil)
        }
    }
}
