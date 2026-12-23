// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGames
public import SwiftUI
import UniformTypeIdentifiers

/// A window of the editor: the map fills it, and everything else floats over the map on glass.
///
/// ```swift
/// WindowGroup(for: URL.self) { $url in MapWindow(url: $url, library: library) }
///     .windowStyle(.hiddenTitleBar)
/// ```
public struct MapWindow: View {
    /// The identifier of the group of map windows.
    public static let id = "map"

    /// The map's file, or `nil` for the start panel.
    @Binding private var url: URL?

    /// The window's model.
    @State private var model: MapWindowModel

    /// Whether the window fills the screen.
    @State private var isFullScreen = false

    /// Opens another map in a window of its own.
    @Environment(\.openWindow) private var openWindow

    /// Creates a window.
    ///
    /// - Parameters:
    ///   - url: The map's file, or `nil` for the start panel.
    ///   - library: The games that are set up.
    public init(url: Binding<URL?>, library: GameLibrary) {
        _url = url
        _model = State(initialValue: MapWindowModel(library: library))
    }

    /// The views with the pills and panels over them, or the start panel.
    public var body: some View {
        @Bindable var model = model
        ZStack {
            Color.black
            switch model.phase {
            case .open(let map):
                EditorView(model: model, map: map, isFullScreen: isFullScreen)
                    // Another map in this window is another view, with its own layer to draw into.
                    .id(ObjectIdentifier(map.scene))
            case .opening: ProgressView()
            case .start, .failed, .asking: StartPanel(model: model)
            }
        }
        .background {
            WindowChrome(
                model: model, title: title, isEdited: model.map?.session.needsSaving ?? false,
                isFullScreen: $isFullScreen)
        }
        .ignoresSafeArea()
        .frame(minWidth: 960, minHeight: 600)
        .focusedSceneValue(model)
        .navigationTitle(title)
        .task(id: url) { await model.open(url) }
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
            if case .changedOnDisk(let file) = problem {
                Button("Save Anyway", role: .destructive) {
                    Task { await model.save(to: file, replacingOtherChanges: true) }
                }
                Button("Cancel", role: .cancel) {}
            }
        } message: {
            Text($0.message)
        }
    }

    /// Opens a map here when the window shows the start panel, or in a window of its own.
    ///
    /// - Parameter file: The map's file.
    private func open(_ file: URL) {
        if model.map == nil { model.wantedURL = file } else { openWindow(value: file) }
    }

    /// The window's name in the Window menu and in Mission Control.
    private var title: String {
        guard let map = model.map else { return "SwiftRadiant" }
        return map.session.fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled"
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

/// An open map with its pills.
private struct EditorView: View {
    /// The window's model.
    let model: MapWindowModel

    /// The map.
    let map: MapWindowModel.OpenMap

    /// Whether the window fills the screen.
    let isFullScreen: Bool

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                ViewportView(model: model, scene: map.scene)
                ViewLabelsView(labels: model.labels)
                GlassEffectContainer(spacing: 4) {
                    ZStack(alignment: .topLeading) {
                        viewPills(in: geometry.size)
                        bars
                    }
                }
            }
        }
        .task { await map.scene.follow(files: map.files, addOn: map.addOn) }
        .task { await map.scene.followSelection() }
        .task { await keepFirstPicture() }
        .task { await measureIfAsked() }
    }

    /// The pills at the window's top and bottom.
    private var bars: some View {
        ZStack {
            ToolPill(state: model.state).frame(maxHeight: .infinity, alignment: .top)
            StatusPill(map: map).frame(maxHeight: .infinity, alignment: .bottom)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: GlassMetrics.spacing) {
                    NamePill(session: map.session, isFullScreen: isFullScreen)
                    if panels.showsMap { MapPanel(model: model, session: map.session, panels: panels) }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: GlassMetrics.spacing) {
                    PanelPill(panels: panels)
                    if panels.showsInspector { InspectorPanel(map: map, panels: panels) }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            // The panels end above the pills in the lower corners.
            .padding(.bottom, GlassMetrics.pillHeight + GlassMetrics.spacing)
        }
        .padding(GlassMetrics.inset)
    }

    /// Which panels are open.
    private var panels: PanelState { model.panels }

    /// Keeps a picture for the start panel once the textures are there.
    private func keepFirstPicture() async {
        let isReady = Observations { [scene = map.scene] in scene.hasShapes && scene.progress == nil }
        for await isReady in isReady where isReady {
            await model.keepPicture()
            return
        }
    }

    /// The pill of each view, in the corner nearest the window's.
    ///
    /// - Parameter size: The window's size.
    /// - Returns: The pills.
    private func viewPills(in size: CGSize) -> some View {
        ForEach(model.state.frames(in: size), id: \.index) { index, frame in
            ViewPill(state: model.state, index: index, hasArrangement: frame.origin == .zero)
                .padding(GlassMetrics.inset)
                .padding(frame.minX == 0 ? .leading : .trailing, shift(ofPillIn: frame, size: size))
                .frame(
                    width: frame.width, height: frame.height,
                    alignment: frame.minX == 0 ? .bottomLeading : .bottomTrailing
                )
                .offset(x: frame.minX, y: frame.minY)
        }
    }

    /// Returns how far a view's pill moves inwards to stay clear of a panel that covers its corner.
    ///
    /// - Parameters:
    ///   - frame: The view's frame.
    ///   - size: The window's size.
    /// - Returns: The distance. It is 0 in the window's lower corners, above which the panels end.
    private func shift(ofPillIn frame: CGRect, size: CGSize) -> CGFloat {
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
        model.viewport?.start(flight) { report in
            print(report)
            NSApplication.shared.terminate(nil)
        }
    }
}
