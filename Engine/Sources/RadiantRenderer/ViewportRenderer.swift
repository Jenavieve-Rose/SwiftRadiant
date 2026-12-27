// SPDX-License-Identifier: GPL-2.0-or-later
public import Metal
import QuartzCore
public import RadiantImages

/// Draws a map's views into a window with Metal 4.
///
/// One renderer fills one surface, with any number of views side by side. It draws only when asked, and keeps up to
/// three frames in flight. Metal 4 keeps nothing alive for the GPU, so the renderer does: its buffers and textures stay
/// in a residency set, and it waits for the GPU before it lets go of any.
///
/// ```swift
/// let renderer = try ViewportRenderer(device: device, surface: LayerSurface(layer: layer, device: device))
/// renderer.apply(await builder.update(shapes, change: change))
/// try renderer.draw(views, theme: .dark, pixelsPerPoint: 2)
/// ```
@MainActor
public final class ViewportRenderer {
    /// The number of frames that can be on their way at once.
    static let slotCount = 3

    /// The longest to wait for the GPU, in milliseconds.
    static let patience: UInt64 = 10_000

    /// The GPU.
    let device: any MTLDevice

    /// Where frames go.
    public private(set) var surface: any FrameSurface

    /// The queue frames are committed to.
    let queue: any MTL4CommandQueue

    /// How to draw.
    let pipelines: Pipelines

    /// Which buffers a draw's shaders read.
    let arguments: any MTL4ArgumentTable

    /// What keeps the renderer's buffers and textures in the GPU's reach.
    let residency: any MTLResidencySet

    /// The event that reaches a frame's number when the GPU has finished it.
    let finished: any MTLSharedEvent

    /// What the GPU says about finished frames.
    let log = FrameLog()

    /// The frames in flight.
    var slots: [FrameSlot]

    /// The scene's textures.
    var textures: TextureStore

    /// The colour and depth samples, which never leave the GPU's own memory.
    var samples: (color: any MTLTexture, depth: any MTLTexture)

    /// How much of the scene there is.
    private(set) var counts = SceneCounts()

    /// What can be seen through.
    private(set) var seeThrough: [SeeThroughPart] = []

    /// A Boolean value that indicates whether textures were added since the last frame.
    var hasNewTextures = false

    /// A Boolean value that indicates whether any object is selected.
    private(set) var hasSelection = false

    /// The number of the last frame.
    var frame: UInt64 = 0

    /// How each object is shown, by its slot in ``SceneUpdate/slots``.
    public var states: [ObjectState] = [] {
        didSet {
            guard states != oldValue else { return }
            hasSelection = states.contains { $0.flags.contains(.selected) }
            writeStates()
            if states.count != oldValue.count, !markedFaces.isEmpty || !links.isEmpty || !guides.isEmpty {
                writeMarks()
            }
        }
    }

    /// The corners of the faces that are selected by themselves.
    public var markedFaces: [[SIMD3<Double>]] = [] {
        didSet { if markedFaces != oldValue { writeMarks() } }
    }

    /// The lines from entities to those they act on.
    public var links: [SceneLink] = [] { didSet { if links != oldValue { writeMarks() } } }

    /// The lines that belong to no object.
    public var guides: [SceneGuide] = [] {
        didSet {
            guard guides != oldValue else { return }
            guideLines = nil
            writeStates()
            writeMarks()
        }
    }

    /// The lines of ``guides`` with the number of the first one's state, or `nil` when they have to be made again.
    ///
    /// There can be thousands, which a drag of a face or of a linked entity leaves as they are.
    private var guideLines: (object: UInt32, lines: [SceneLine])?

    /// How many corners ``markedFaces`` has, and how many lines go with them, with ``links`` and with ``guides``.
    private(set) var markCounts = (corners: 0, lines: 0)

    /// Returns the Mac's GPU.
    ///
    /// - Returns: The GPU.
    /// - Throws: ``RendererError`` when there is none that knows Metal 4.
    public static func makeDevice() throws(RendererError) -> any MTLDevice {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.metal4) else {
            throw RendererError("This Mac has no GPU that supports Metal 4")
        }
        return device
    }

    /// Sets the renderer up.
    ///
    /// - Parameters:
    ///   - device: The GPU, from ``makeDevice()``.
    ///   - surface: Where frames go.
    /// - Throws: ``RendererError`` when a part can't be made.
    public init(device: any MTLDevice, surface: any FrameSurface) throws(RendererError) {
        self.device = device
        self.surface = surface
        do {
            queue = try device.makeMTL4CommandQueue(descriptor: MTL4CommandQueueDescriptor())
            let library = try device.makeDefaultLibrary(bundle: .module)
            let compiler = try device.makeCompiler(descriptor: MTL4CompilerDescriptor())
            pipelines = try Pipelines(device: device, library: library, compiler: compiler)
            let table = MTL4ArgumentTableDescriptor()
            table.maxBufferBindCount = 5
            arguments = try device.makeArgumentTable(descriptor: table)
            residency = try device.makeResidencySet(descriptor: MTLResidencySetDescriptor())
        } catch {
            throw (error as? RendererError) ?? RendererError("Couldn't set up Metal: \(error.localizedDescription)")
        }
        guard let finished = device.makeSharedEvent() else { throw RendererError("Couldn't make an event") }
        self.finished = finished
        slots = try (0..<Self.slotCount).map { index throws(RendererError) in
            try FrameSlot(device: device, index: index)
        }
        textures = try TextureStore(device: device, residency: residency)
        samples = try Self.makeSamples(device: device, size: surface.size)
        residency.addAllocations(slots.flatMap(\.allocations))
        residency.commit()
        queue.addResidencySets([residency, surface.residencySet])
        // Draws read these buffers even while the scene is empty.
        states = [ObjectState()]
        // Setting them here doesn't write them.
        writeStates()
        growMaterials(to: MaterialNames.reservedCount)
    }

    isolated deinit {
        _ = finished.wait(untilSignaledValue: frame, timeoutMS: Self.patience)
        queue.removeResidencySets([residency, surface.residencySet])
    }

    /// How long the latest frames took.
    public var times: FrameTimes { log.times }

    /// Starts measuring anew.
    public func resetTimes() { log.record { $0 = FrameTimes() } }

    /// Takes a change of the scene, which the next frame shows.
    ///
    /// Set ``states`` to match before that frame, as slots may have changed hands.
    ///
    /// - Parameter update: The change, in the order the builder made them.
    public func apply(_ update: SceneUpdate) {
        for index in slots.indices {
            slots[index].vertices.add(update.vertices)
            slots[index].solid.add(update.solid)
            slots[index].cutOut.add(update.cutOut)
            slots[index].lines.add(update.lines)
        }
        counts = update.counts
        seeThrough = update.seeThrough
        growMaterials(to: update.materialCount)
        if states.count < update.slotCount {
            states += Array(repeating: ObjectState(), count: update.slotCount - states.count)
        }
    }

    /// Hands the objects' states to the frames that come.
    private func writeStates() {
        // After the objects come what belongs to none: the marked faces with the links, and then each guide.
        let marks = [ObjectState(flags: .selected)] + guides.map { ObjectState(guide: $0) }
        for index in slots.indices { slots[index].states.replace(with: states + marks) }
    }

    /// Hands the marked faces, the links and the guides to the frames that come.
    private func writeMarks() {
        let object = UInt32(states.count)
        let corners = markedFaces.flatMap { face in
            (1..<max(1, face.count - 1)).flatMap { [face[0], face[$0], face[$0 + 1]] }
        }
        let vertices = corners.map {
            SceneVertex(position: $0, texture: .zero, normal: 0, object: object, material: MaterialNames.colorMaterial)
        }
        let edges = markedFaces.lazy.flatMap { face in
            face.indices.map { SceneLine(face[$0], face[($0 + 1) % face.count], object: object) }
        }
        if guideLines?.object != object + 1 {
            let made = guides.enumerated().flatMap { $1.lines(object: object + 1 + UInt32($0)) }
            guideLines = (object + 1, made)
        }
        let lines =
            edges + links.flatMap { $0.lines.map { SceneLine($0.start, $0.end, object: object) } }
            + (guideLines?.lines ?? [])
        markCounts = (vertices.count, lines.count)
        for index in slots.indices {
            slots[index].marks.replace(with: vertices)
            slots[index].markLines.replace(with: lines)
        }
    }

    /// Gives a material its picture.
    ///
    /// - Parameters:
    ///   - image: The picture.
    ///   - position: The texture's position among all that updates named in ``SceneUpdate/newTextures``, from 0.
    ///   - name: The texture's name.
    ///   - opacity: What the picture's own opacity is multiplied by, for a texture that is ``MaterialKind/blended``.
    /// - Throws: ``RendererError`` when there is no memory for it.
    public func setTexture(_ image: RGBAImage, at position: Int, name: String, opacity: Float = 1) throws(RendererError)
    {
        let patches = try textures.set(
            image, for: position + MaterialNames.reservedCount, opacity: opacity, label: name, device: device,
            residency: residency)
        for index in slots.indices { slots[index].materials.add(patches) }
        hasNewTextures = true
    }

    /// Makes room for more materials.
    ///
    /// - Parameter count: The number of materials.
    private func growMaterials(to count: Int) {
        let patches = textures.grow(to: count)
        for index in slots.indices { slots[index].materials.add(patches) }
    }

    /// Changes the size of the surface.
    ///
    /// - Parameter size: The new width and height in pixels.
    /// - Throws: ``RendererError`` when a texture can't be made or the GPU has stopped.
    public func resize(to size: SIMD2<Int>) throws(RendererError) {
        let size = pointwiseMax(size, .one)
        guard size != surface.size else { return }
        try finish()
        try surface.resize(to: size)
        samples = try Self.makeSamples(device: device, size: size)
    }

    /// Draws into another surface from now on.
    ///
    /// The renderer must be idle: see ``finish()``.
    ///
    /// - Parameter surface: The surface.
    /// - Returns: The surface and the samples that were used until now, for ``restore(_:)``.
    /// - Throws: ``RendererError`` when there is no memory.
    func replaceSurface(
        with surface: any FrameSurface
    ) throws(RendererError) -> (surface: any FrameSurface, color: any MTLTexture, depth: any MTLTexture) {
        let old = (surface: self.surface, color: samples.color, depth: samples.depth)
        samples = try Self.makeSamples(device: device, size: surface.size)
        queue.addResidencySet(surface.residencySet)
        self.surface = surface
        return old
    }

    /// Goes back to the surface before ``replaceSurface(with:)``.
    ///
    /// The renderer must be idle.
    ///
    /// - Parameter old: What that returned.
    func restore(_ old: (surface: any FrameSurface, color: any MTLTexture, depth: any MTLTexture)) {
        queue.removeResidencySet(surface.residencySet)
        surface = old.surface
        samples = (old.color, old.depth)
    }

    /// Waits until the GPU has finished every frame.
    ///
    /// - Throws: ``RendererError`` when the GPU has stopped or reported an error.
    public func finish() throws(RendererError) {
        guard finished.wait(untilSignaledValue: frame, timeoutMS: Self.patience) else {
            throw RendererError("The GPU has stopped")
        }
        try log.check()
    }

    /// Makes the textures that hold a frame's samples.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - size: The width and height in pixels.
    /// - Returns: The colour and the depth.
    /// - Throws: ``RendererError`` when they can't be made.
    private static func makeSamples(
        device: any MTLDevice, size: SIMD2<Int>
    ) throws(RendererError) -> (color: any MTLTexture, depth: any MTLTexture) {
        func texture(_ format: MTLPixelFormat, _ label: String) throws(RendererError) -> any MTLTexture {
            let descriptor = MTLTextureDescriptor()
            descriptor.textureType = .type2DMultisample
            descriptor.pixelFormat = format
            descriptor.width = size.x
            descriptor.height = size.y
            descriptor.sampleCount = Pipelines.sampleCount
            descriptor.storageMode = .memoryless
            descriptor.usage = .renderTarget
            guard let texture = device.makeTexture(descriptor: descriptor) else {
                throw RendererError("Couldn't make a frame of \(size.x) × \(size.y) pixels")
            }
            texture.label = label
            return texture
        }
        return (try texture(Pipelines.pixelFormat, "Colour samples"), try texture(Pipelines.depthFormat, "Depth"))
    }
}
