// SPDX-License-Identifier: GPL-2.0-or-later
import Metal

/// A buffer of one frame slot, which follows the scene by patches.
///
/// Every slot has its own copy of the scene. A patch is written into a slot's copy when the slot begins a frame, and by
/// then the GPU has finished with it. So nothing the GPU reads is ever written, and no frame waits for an edit.
struct SlotBuffer<Element: BitwiseCopyable & Sendable> {
    /// The buffer.
    private(set) var buffer: any MTLBuffer

    /// The number of elements the buffer has room for.
    private var capacity: Int

    /// The patches that haven't been written yet, in order.
    private var pending = BufferPatches<Element>()

    /// The buffer's name in Metal's tools.
    private let label: String

    /// Makes a buffer.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - label: The buffer's name in Metal's tools.
    ///   - capacity: The number of elements to make room for.
    /// - Throws: ``RendererError`` when there is no memory for it.
    init(device: any MTLDevice, label: String, capacity: Int = 1024) throws(RendererError) {
        buffer = try Self.makeBuffer(device: device, label: label, capacity: capacity)
        self.label = label
        self.capacity = capacity
    }

    /// Remembers new content until the slot's next frame.
    ///
    /// - Parameter patches: The content.
    mutating func add(_ patches: BufferPatches<Element>) { pending.append(patches) }

    /// Replaces everything at the slot's next frame.
    ///
    /// - Parameter elements: The new content.
    mutating func replace(with elements: [Element]) {
        pending = BufferPatches()
        pending.write(elements, at: 0)
    }

    /// Writes what is waiting.
    ///
    /// The GPU must be done with the slot.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - residency: What keeps the renderer's buffers in the GPU's reach.
    /// - Returns: `true` if the buffer was replaced by a larger one, so that `residency` must be committed.
    /// - Throws: ``RendererError`` when there is no memory for a larger buffer.
    mutating func write(device: any MTLDevice, residency: any MTLResidencySet) throws(RendererError) -> Bool {
        guard !pending.patches.isEmpty else { return false }
        let grows = pending.end > capacity
        if grows {
            let larger = max(pending.end, capacity * 3 / 2)
            let replacement = try Self.makeBuffer(device: device, label: label, capacity: larger)
            // Both buffers hold at least the old capacity.
            unsafe replacement.contents().copyMemory(
                from: buffer.contents(), byteCount: capacity * MemoryLayout<Element>.stride)
            residency.removeAllocation(buffer)
            residency.addAllocation(replacement)
            buffer = replacement
            capacity = larger
        }
        for patch in pending.patches {
            patch.elements.withUnsafeBytes { bytes in
                guard let base = bytes.baseAddress else { return }
                // `end` covers every patch, and the buffer holds that many elements.
                unsafe (buffer.contents() + patch.start * MemoryLayout<Element>.stride).copyMemory(
                    from: base, byteCount: bytes.count)
            }
        }
        pending = BufferPatches()
        return grows
    }

    /// Makes a buffer the CPU and the GPU share.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - label: The buffer's name in Metal's tools.
    ///   - capacity: The number of elements.
    /// - Returns: The buffer.
    /// - Throws: ``RendererError`` when there is no memory for it.
    private static func makeBuffer(
        device: any MTLDevice, label: String, capacity: Int
    ) throws(RendererError) -> any MTLBuffer {
        let length = capacity * MemoryLayout<Element>.stride
        guard let buffer = device.makeBuffer(length: length, options: .storageModeShared) else {
            throw RendererError("There is no memory for \(label.lowercased())")
        }
        buffer.label = label
        return buffer
    }
}

/// What one of the frames in flight owns.
struct FrameSlot {
    /// The space between two views' uniforms.
    static let uniformStride = 256

    /// The largest number of views in a frame.
    static let viewLimit = 8

    /// Where the frame's commands are recorded.
    let allocator: any MTL4CommandAllocator

    /// The frame's commands.
    let commandBuffer: any MTL4CommandBuffer

    /// Each view's ``ViewUniforms``, and after them the three choices of lines.
    let uniforms: any MTLBuffer

    /// The scene's corners.
    var vertices: SlotBuffer<SceneVertex>

    /// The solid triangles.
    var solid: SlotBuffer<UInt32>

    /// The triangles with holes.
    var cutOut: SlotBuffer<UInt32>

    /// The see-through triangles of every view, each from back to front.
    var seeThrough: SlotBuffer<UInt32>

    /// The lines.
    var lines: SlotBuffer<SceneLine>

    /// The triangles of the faces that are selected by themselves.
    var marks: SlotBuffer<SceneVertex>

    /// Those faces' edges.
    var markLines: SlotBuffer<SceneLine>

    /// How each object is shown.
    var states: SlotBuffer<ObjectState>

    /// The materials.
    var materials: SlotBuffer<MaterialRecord>

    /// The number of the frame the slot last held, or 0.
    var frame: UInt64 = 0

    /// Makes a slot.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - index: The slot's position.
    /// - Throws: ``RendererError`` when a part can't be made.
    init(device: any MTLDevice, index: Int) throws(RendererError) {
        let length = Self.uniformStride * (Self.viewLimit + 3)
        guard let allocator = device.makeCommandAllocator(), let commandBuffer = device.makeCommandBuffer(),
            let uniforms = device.makeBuffer(length: length, options: .storageModeShared)
        else { throw RendererError("Couldn't set up a frame") }
        commandBuffer.label = "Frame \(index)"
        uniforms.label = "Views \(index)"
        for choice in 0..<UInt32(3) {
            // The buffer has three strides after the views'.
            unsafe uniforms.contents().storeBytes(
                of: choice, toByteOffset: Self.uniformStride * (Self.viewLimit + Int(choice)), as: UInt32.self)
        }
        self.allocator = allocator
        self.commandBuffer = commandBuffer
        self.uniforms = uniforms
        vertices = try SlotBuffer(device: device, label: "Corners \(index)")
        solid = try SlotBuffer(device: device, label: "Solid triangles \(index)")
        cutOut = try SlotBuffer(device: device, label: "Triangles with holes \(index)")
        seeThrough = try SlotBuffer(device: device, label: "See-through triangles \(index)")
        lines = try SlotBuffer(device: device, label: "Lines \(index)")
        marks = try SlotBuffer(device: device, label: "Marked faces \(index)")
        markLines = try SlotBuffer(device: device, label: "Marked edges \(index)")
        states = try SlotBuffer(device: device, label: "Objects \(index)")
        materials = try SlotBuffer(device: device, label: "Materials \(index)")
    }

    /// The buffers to keep in the GPU's reach.
    var allocations: [any MTLAllocation] {
        [
            uniforms, vertices.buffer, solid.buffer, cutOut.buffer, seeThrough.buffer, lines.buffer, marks.buffer,
            markLines.buffer, states.buffer, materials.buffer,
        ]
    }

    /// Writes everything that is waiting into the slot's buffers.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - residency: What keeps the renderer's buffers in the GPU's reach.
    /// - Throws: ``RendererError`` when there is no memory for a larger buffer.
    mutating func write(device: any MTLDevice, residency: any MTLResidencySet) throws(RendererError) {
        var hasGrown = try vertices.write(device: device, residency: residency)
        hasGrown = try solid.write(device: device, residency: residency) || hasGrown
        hasGrown = try cutOut.write(device: device, residency: residency) || hasGrown
        hasGrown = try seeThrough.write(device: device, residency: residency) || hasGrown
        hasGrown = try lines.write(device: device, residency: residency) || hasGrown
        hasGrown = try marks.write(device: device, residency: residency) || hasGrown
        hasGrown = try markLines.write(device: device, residency: residency) || hasGrown
        hasGrown = try states.write(device: device, residency: residency) || hasGrown
        hasGrown = try materials.write(device: device, residency: residency) || hasGrown
        if hasGrown { residency.commit() }
    }

    /// Writes a view's uniforms.
    ///
    /// - Parameters:
    ///   - uniforms: The uniforms.
    ///   - view: The view's position, below ``viewLimit``.
    func write(_ uniforms: ViewUniforms, view: Int) {
        precondition((0..<Self.viewLimit).contains(view), "too many views")
        unsafe self.uniforms.contents().storeBytes(
            of: uniforms, toByteOffset: view * Self.uniformStride, as: ViewUniforms.self)
    }

    /// Returns where a view's uniforms lie.
    ///
    /// - Parameter view: The view's position.
    /// - Returns: The address on the GPU.
    func uniformAddress(view: Int) -> MTLGPUAddress { uniforms.gpuAddress + UInt64(view * Self.uniformStride) }

    /// Returns where a choice of lines lies.
    ///
    /// - Parameter choice: The choice.
    /// - Returns: The address on the GPU.
    func address(of choice: LineChoice) -> MTLGPUAddress {
        uniformAddress(view: Self.viewLimit + choice.rawValue)
    }
}

/// Which lines a draw shows (`LineChoice`, `Shaders/Lines.metal`).
enum LineChoice: Int {
    /// Those of objects that aren't selected.
    case plain

    /// Those of selected objects, where nothing hides them.
    case selected

    /// Those of selected objects, where something does.
    case hidden
}
