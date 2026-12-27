// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGames
import SwiftUI

/// An open map with everything that floats over it.
struct EditorView: View {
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
            floating
        }
        .toolbar {
            EditorToolbar(
                scene: map.scene, tools: map.scene.tools, state: model.state, panels: panels,
                play: map.compile.isAvailable && !map.compile.isPlaying ? { Task { await model.play() } } : nil)
        }
        .navigationSubtitle(map.session.profile.name)
        .sheet(isPresented: Bindable(panels).isReplacingTexture) { ReplaceTextureSheet(tools: map.scene.tools) }
        .sheet(isPresented: Bindable(panels).isHollowing) {
            ThicknessSheet(action: "Hollow", gridStep: model.state.gridStep) { thickness, _ in
                map.scene.tools.hollow(thickness: thickness)
            }
        }
        .sheet(isPresented: Bindable(panels).isThickening) {
            ThicknessSheet(action: "Thicken", gridStep: model.state.gridStep, hasEdges: true) {
                map.scene.tools.thickenPatches(by: $0, closesEdges: $1)
            }
        }
        .sheet(isPresented: Bindable(panels).isMakingSheet) {
            PatchGridSheet(tools: map.scene.tools, view: model.state.viewAxis)
        }
        .modifier(CompileQuestion(compile: map.compile))
        .alert("The Map Can’t Be Played", isPresented: hasPlayProblem, presenting: model.playProblem) { _ in
        } message: {
            Text($0)
        }
        .modifier(DocumentTitle(url: map.session.fileURL))
        .task { await map.scene.follow(files: map.files, addOn: map.addOn) }
        .task { await map.scene.followSelection() }
        .task { await map.scene.followIssues(files: map.files) }
        .task { await map.scene.followGuides() }
        .task { await map.autosave?.follow() }
        // Scripts are written in another app, so they may be new when this one is in front again.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            map.scene.scriptRevision += 1
        }
        .task { await keepFirstPicture() }
        .task { await measureIfAsked() }
    }

    /// The panels, and the text at the window's bottom.
    private var floating: some View {
        ZStack {
            // One view has controls in the left corner only, four have them in both.
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: GlassMetrics.spacing) {
                    if map.scene.tools.tool == .draw { ShapeControl(tools: map.scene.tools) }
                    StatusText(model: model, map: map, state: model.state, panels: panels)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: hasFourViews ? .bottom : .bottomTrailing)
            // Without a container, as that would melt panels together where the user puts one over another.
            PanelLayout(places: panels.places.all, drag: panels.drag) {
                if panels.showsMap { panel(.map) { MapPanel(model: model, scene: map.scene, panels: panels) } }
                if panels.showsUV { panel(.uv) { UVPanel(model: model, scene: map.scene, panels: panels) } }
                if panels.showsCompile {
                    panel(.compile) { CompilePanel(model: model, map: map, panels: panels) }
                }
                if panels.showsInspector {
                    panel(.inspector) { InspectorPanel(model: model, map: map, panels: panels) }
                }
                if panels.showsBrowser {
                    panel(.browser) { BrowserPanel(model: model, scene: map.scene, panels: panels) }
                }
            }
            .coordinateSpace(PanelLayout.space)
            .onGeometryChange(for: CGSize.self, of: \.size) { panels.area = $0 }
            // The panels end above the controls in the lower corners.
            .padding(.bottom, GlassMetrics.controlHeight + GlassMetrics.spacing)
        }
        .environment(panels)
        .padding(GlassMetrics.inset)
        // However a panel is opened: with the toolbar, a menu or a key.
        .animation(
            reducesMotion ? nil : .default,
            value: [panels.showsMap, panels.showsInspector, panels.showsBrowser, panels.showsUV, panels.showsCompile]
        )
        .animation(reducesMotion ? nil : .default, value: panels.places.hasMoved)
    }

    /// Returns a panel for the layout, which has to know which one it is.
    ///
    /// - Parameters:
    ///   - kind: Which panel it is.
    ///   - content: The panel.
    /// - Returns: The panel, over those that were used before it.
    private func panel(_ kind: PanelKind, @ViewBuilder content: () -> some View) -> some View {
        content().layoutValue(key: PanelLayout.Kind.self, value: kind).zIndex(
            Double(panels.order.firstIndex(of: kind) ?? 0))
    }

    /// Whether the alert about playing is open.
    private var hasPlayProblem: Binding<Bool> {
        Binding {
            model.playProblem != nil
        } set: {
            if !$0 { model.playProblem = nil }
        }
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
        let widths =
            (frame.minX == 0
            ? [panels.showsMap ? PanelKind.map : nil]
            : [panels.showsInspector ? .inspector : nil, panels.showsCompile ? .compile : nil])
            // A panel that was moved isn't in the corner any more.
            .compactMap(\.self).filter { panels.places.all[$0] == nil }.map(\.width)
        return widths.max().map { $0 + GlassMetrics.spacing } ?? 0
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
