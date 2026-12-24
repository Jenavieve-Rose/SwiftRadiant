// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import QuartzCore
import RadiantEditor
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import simd

/// The one AppKit view of the editor: it hosts the Metal layer that fills the window, and takes the mouse, the trackpad
/// and the keys that fly.
///
/// It draws on the screen's refreshes, but only while something changes. With nothing to draw its display link rests.
final class ViewportNSView: NSView, CAMetalDisplayLinkDelegate {
    /// The map as it is drawn.
    let scene: MapScene

    /// What the views show.
    let state: ViewState

    /// The numbers over the views.
    let labels: ViewLabels

    /// Called for a key that no menu has: Tab, which hides the panels.
    var onTab: () -> Void = {}

    /// Called for Edit > Select All while the map has the keys.
    var onSelectAll: () -> Void = {}

    /// Called when the map gets the keys, and so before a click in it does anything.
    var onFocus: () -> Void = {}

    /// Returns what is dragged out of the browser.
    var draggedItem: () -> BrowserItem? = { nil }

    /// Called with what was dropped into the map.
    var onDrop: (BrowserItem) -> Void = { _ in }

    /// Called with the reason why something can't be pasted.
    var onPasteProblem: (String) -> Void = { _ in }

    /// Where copied objects go, and pasted ones come from.
    var pasteboard = NSPasteboard.general

    /// The keys that fly.
    var motion = FlyMotion()

    /// What a drag that is under way does.
    var drag: ViewportDrag?

    /// The place of the last click and what was under it, so that clicking again goes on to what is behind.
    var lastClick: ClickTarget?

    /// What the first click of a double-click was on.
    var firstClicked: MapDocument.ObjectID?

    /// A press of the left button that hasn't become a drag yet.
    var press: LeftPress?

    /// The view a tool's drag began in, by its position, while one is under way.
    var toolView: Int?

    /// What the pointer's latest place in a tool's drag does, which isn't worked out yet.
    var waitingStep: (() -> Void)?

    /// The box that the ring under way goes around, which stays while what is in it turns.
    var ringBox: MapBox?

    /// The point of a cut that is dragged, with where the press was.
    ///
    /// A press that made the first point can drag out the
    /// second.
    var clipDrag: (index: Int, start: CGPoint, isNew: Bool)?

    /// Tells the window about a click: what was found, and whether it adds to the selection.
    let onSelect: (ClickTarget?, Bool) -> Void

    /// The display link, while the view is in a window.
    private var link: CAMetalDisplayLink?

    /// The time of the frame before, or 0 after a rest.
    private var lastTime = 0.0

    /// A Boolean value that indicates whether the next refresh has something to draw.
    private var needsFrame = true

    /// A measured flight, with its start and what to do at its end.
    private var flight: (plan: Flight, start: Double, done: (FrameReport) -> Void)?

    /// A measured drag.
    var trial: DragTrial? {
        didSet {
            // Frames of a covered window aren't asked for.
            unsafe window?.level = .floating
            wake()
        }
    }

    /// The number of frames of the measured flight that the app was late with.
    private var lateCount = 0

    /// The number of refreshes in a measured flight for which the system asked for no frame.
    private var unaskedCount = 0

    /// Creates the view.
    ///
    /// - Parameters:
    ///   - scene: The map as it is drawn.
    ///   - state: What the views show.
    ///   - labels: The numbers over the views.
    ///   - onSelect: Takes a click.
    init(
        scene: MapScene, state: ViewState, labels: ViewLabels, onSelect: @escaping (ClickTarget?, Bool) -> Void
    ) {
        self.scene = scene
        self.labels = labels
        self.state = state
        self.onSelect = onSelect
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Views of the map")
        scene.onChange = { [weak self] in self?.wake() }
    }

    /// Not available: the view is made in code.
    ///
    /// - Parameter coder: Unused.
    required init?(coder: NSCoder) { nil }

    override func makeBackingLayer() -> CALayer { scene.layer }

    override var isFlipped: Bool { true }

    override var acceptsFirstResponder: Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    /// Draws at the next refresh.
    func wake() {
        needsFrame = true
        link?.isPaused = false
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        // NSView's window is an unowned reference; AppKit clears it before the window goes.
        guard let window = unsafe window else {
            stopInput()
            return
        }
        scene.layer.isOpaque = true
        matchLayerToView()
        let link = CAMetalDisplayLink(metalLayer: scene.layer)
        link.delegate = self
        // One frame on the screen and one on its way: what a window needs, and no more delay than that.
        link.preferredFrameLatency = 2
        let fastest = Float(window.screen?.maximumFramesPerSecond ?? 60)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, fastest), maximum: fastest, preferred: fastest)
        link.add(to: .main, forMode: .common)
        self.link = link
        window.makeFirstResponder(self)
        wake()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        matchLayerToView()
        wake()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        matchLayerToView()
        wake()
    }

    /// Gives the layer the view's size in the screen's pixels.
    private func matchLayerToView() {
        let scale = unsafe window?.backingScaleFactor ?? 1
        let size = CGSize(
            width: max(1, (bounds.width * scale).rounded()), height: max(1, (bounds.height * scale).rounded()))
        if scene.layer.contentsScale != scale { scene.layer.contentsScale = scale }
        if scene.layer.drawableSize != size { scene.layer.drawableSize = size }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        // A drawn brush follows the pointer to its height without a button.
        addTrackingArea(
            NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func becomeFirstResponder() -> Bool {
        onFocus()
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        stopInput()
        return super.resignFirstResponder()
    }

    /// Moves the viewer and draws, or rests when nothing changes.
    ///
    /// - Parameters:
    ///   - link: The display link.
    ///   - update: The refresh, with what to draw into.
    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        let time = update.targetPresentationTimestamp
        let duration = 1 / Double(unsafe window?.screen?.maximumFramesPerSecond ?? 60)
        defer { if flight != nil, CACurrentMediaTime() > update.targetTimestamp { lateCount += 1 } }
        // After a rest, and after a hitch, one ordinary frame's time is right.
        let seconds = lastTime == 0 ? duration : min(0.05, time - lastTime)
        if motion.isMoving {
            motion.move(&state.camera, seconds: seconds)
            needsFrame = true
        }
        fly(at: time, refresh: duration)
        // The mouse reports more often than the screen shows, so a drag is worked out once for each frame.
        followPointerWhenReady()
        if let trial, trial.step(in: scene, at: time) { needsFrame = true }
        guard needsFrame else {
            link.isPaused = true
            lastTime = 0
            return
        }
        if flight != nil, lastTime != 0 { unaskedCount += max(0, Int(((time - lastTime) / duration).rounded()) - 1) }
        lastTime = time
        guard bounds.width >= 1, bounds.height >= 1 else { return }
        let scale = unsafe window?.backingScaleFactor ?? 1
        updateLabels()
        needsFrame = !scene.draw(state, size: bounds.size, pixelsPerPoint: scale, into: update.drawable)
    }

    /// Works out the numbers and the handles over the views.
    func updateLabels() {
        let kind: ViewLabels.HandleKind =
            switch scene.tools.tool {
            case .select, .shear: scene.canResize ? .sides : .none
            case .scale: scene.canResize ? .corners : .none
            case .rotate, .bend: .rings
            case .draw, .clip, .vertices, .edges, .faces: .none
            }
        if !scene.tools.isDragging { ringBox = nil }
        labels.update(
            box: scene.selectionBox, state: state, size: bounds.size, kind: kind, ringBox: ringBox,
            ringAxes: scene.tools.tool == .bend ? scene.tools.bendAxes : MapAxis.allCases)
        labels.showCorners(
            scene.tools.cornerHandles, chosen: scene.tools.chosenHandles, state: state, size: bounds.size)
        labels.showNets(scene.tools.patchNets, state: state, size: bounds.size)
        labels.showClip(scene.tools.clipPoints, state: state, size: bounds.size)
        let middles = scene.tools.slidingWalls.compactMap { wall -> MapPoint? in
            guard case .brush(let brush) = scene.shapes[wall.brush]?.outline,
                let corners = brush.faces.first(where: { $0.index == wall.face })?.corners, !corners.isEmpty
            else { return nil }
            return corners.reduce(.zero, +) / Double(corners.count)
        }
        labels.mark(middles, state: state, size: bounds.size)
    }

    /// Starts a measured flight.
    ///
    /// - Parameters:
    ///   - plan: The flight.
    ///   - done: Takes the result.
    func start(_ plan: Flight, done: @escaping (FrameReport) -> Void) {
        flight = (plan, 0, done)
        // Frames of a covered window aren't shown, and couldn't be measured.
        unsafe window?.level = .floating
        wake()
    }

    /// Goes on with a measured flight.
    ///
    /// - Parameters:
    ///   - time: The time of the frame.
    ///   - refresh: The time between two refreshes.
    private func fly(at time: Double, refresh: Double) {
        guard var current = flight else { return }
        if current.start == 0 {
            current.start = time
            flight = current
            lateCount = 0
            unaskedCount = 0
            scene.resetTimes()
        }
        let passed = time - current.start
        state.camera = current.plan.camera(at: passed)
        needsFrame = true
        guard passed >= current.plan.duration else { return }
        flight = nil
        current.done(FrameReport(scene.times, refresh: refresh, late: lateCount, unasked: unaskedCount))
    }
}
