// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import QuartzCore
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

    /// The keys that fly.
    var motion = FlyMotion()

    /// What a drag that is under way does.
    var drag: ViewportDrag?

    /// The place of the last click and what was under it, so that clicking again goes on to what is behind.
    var lastClick: ClickTarget?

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
        guard needsFrame else {
            link.isPaused = true
            lastTime = 0
            return
        }
        if flight != nil, lastTime != 0 { unaskedCount += max(0, Int(((time - lastTime) / duration).rounded()) - 1) }
        lastTime = time
        guard bounds.width >= 1, bounds.height >= 1 else { return }
        let scale = unsafe window?.backingScaleFactor ?? 1
        labels.update(box: scene.selectionBox, state: state, size: bounds.size)
        needsFrame = !scene.draw(state, size: bounds.size, pixelsPerPoint: scale, into: update.drawable)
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
