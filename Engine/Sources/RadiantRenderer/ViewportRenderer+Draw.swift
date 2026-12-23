// SPDX-License-Identifier: GPL-2.0-or-later
import Metal
import QuartzCore
public import RadiantImages
import simd

extension ViewportRenderer {
    /// Draws a view into a picture, without the window.
    ///
    /// It waits for the GPU, so it is for the moments when a pause of a frame or two isn't seen.
    ///
    /// - Parameters:
    ///   - content: What the picture shows.
    ///   - size: The picture's width and height in pixels.
    ///   - theme: The colours.
    /// - Returns: The picture.
    /// - Throws: ``RendererError`` when there is no memory or the GPU has stopped.
    public func picture(
        of content: ViewDescription.Content, size: SIMD2<Int>, theme: ViewTheme
    ) throws(RendererError) -> RGBAImage {
        try finish()
        let memory = try MemorySurface(device: device, size: size)
        let window = try replaceSurface(with: memory)
        defer { restore(window) }
        var view = ViewDescription(content: content, origin: .zero, size: SIMD2<Double>(size))
        view.showsHelpers = false
        try draw([view], theme: theme, pixelsPerPoint: 1)
        try finish()
        var pixels = memory.pixels
        for start in stride(from: 0, to: pixels.count, by: 4) {
            pixels.swapAt(start, start + 2)
            pixels[start + 3] = 255
        }
        return RGBAImage(width: size.x, height: size.y, hasAlpha: false, pixels: pixels)
    }

    /// Draws a frame.
    ///
    /// - Parameters:
    ///   - views: The views, which must not overlap. More than eight are left out.
    ///   - theme: The colours.
    ///   - pixelsPerPoint: The screen's pixels in a point.
    /// - Returns: `false` if the window had nothing to draw on, so that the frame should be asked for again.
    /// - Throws: ``RendererError`` when the GPU has stopped or reported an error, or there is no memory.
    @discardableResult
    public func draw(
        _ views: [ViewDescription], theme: ViewTheme, pixelsPerPoint: Double
    ) throws(RendererError) -> Bool {
        guard let target = surface.next() else { return false }
        let start = CACurrentMediaTime()
        let views = views.prefix(FrameSlot.viewLimit).filter { $0.size.x >= 1 && $0.size.y >= 1 }
        let sorted = sortSeeThrough(for: views)
        // The slot that comes next isn't known before `beginFrame()`, and each keeps only the latest anyway.
        for index in slots.indices { slots[index].seeThrough.replace(with: sorted.indices) }
        let slot = try beginFrame()
        let commandBuffer = slots[slot].commandBuffer
        slots[slot].allocator.reset()
        commandBuffer.beginCommandBuffer(allocator: slots[slot].allocator)
        finishTextures(in: commandBuffer)
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass(into: target.texture, theme)) else {
            commandBuffer.endCommandBuffer()
            commit(commandBuffer, drawable: target.drawable)
            throw RendererError("Couldn't begin a frame")
        }
        encoder.barrier(afterQueueStages: [.blit, .dispatch], beforeStages: .fragment)
        for (index, view) in views.enumerated() {
            slots[slot].write(view.uniforms(theme: theme, pixelsPerPoint: pixelsPerPoint), view: index)
            setViewport(of: view, pixelsPerPoint: pixelsPerPoint, in: encoder)
            bind(slots[slot], view: index)
            encoder.setArgumentTable(arguments, stages: [.vertex, .fragment])
            switch view.content {
            case .solid(_, let style):
                drawSolid(
                    style, seeThrough: sorted.ranges[index], hasFloor: view.floorGridStep != nil, slot: slots[slot],
                    in: encoder)
            case .flat: drawFlat(slot: slots[slot], in: encoder)
            }
        }
        encoder.endEncoding()
        commandBuffer.endCommandBuffer()
        commit(commandBuffer, drawable: target.drawable)
        let time = CACurrentMediaTime() - start
        log.record { $0.cpu.append(time) }
        return true
    }

    /// Describes the one pass of a frame.
    ///
    /// - Parameters:
    ///   - texture: The finished frame.
    ///   - theme: The colours.
    /// - Returns: The pass.
    private func pass(into texture: any MTLTexture, _ theme: ViewTheme) -> MTL4RenderPassDescriptor {
        let pass = MTL4RenderPassDescriptor()
        let background = SIMD3<Double>(theme.background)
        let color = pass.colorAttachments[0]
        color?.texture = samples.color
        color?.resolveTexture = texture
        color?.loadAction = .clear
        color?.storeAction = .multisampleResolve
        color?.clearColor = MTLClearColor(red: background.x, green: background.y, blue: background.z, alpha: 1)
        pass.depthAttachment.texture = samples.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 0
        return pass
    }

    /// Makes the smaller levels of new textures.
    ///
    /// - Parameter commandBuffer: The frame's commands.
    private func finishTextures(in commandBuffer: any MTL4CommandBuffer) {
        guard !textures.unfinished.isEmpty, let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
        for texture in textures.unfinished where texture.mipmapLevelCount > 1 {
            encoder.generateMipmaps(texture: texture)
        }
        encoder.endEncoding()
        textures.finishTextures()
    }

    /// Limits drawing to a view.
    ///
    /// - Parameters:
    ///   - view: The view.
    ///   - pixelsPerPoint: The screen's pixels in a point.
    ///   - encoder: The frame's pass.
    private func setViewport(
        of view: ViewDescription, pixelsPerPoint: Double, in encoder: any MTL4RenderCommandEncoder
    ) {
        let limit = SIMD2<Double>(surface.size)
        let origin = view.origin * pixelsPerPoint
        let size = view.size * pixelsPerPoint
        encoder.setViewport(
            MTLViewport(originX: origin.x, originY: origin.y, width: size.x, height: size.y, znear: 0, zfar: 1))
        let low = SIMD2<Int>(pointwiseMin(limit, pointwiseMax(origin, .zero)).rounded(.down))
        let high = SIMD2<Int>(pointwiseMin(limit, pointwiseMax(origin + size, .zero)).rounded(.up))
        encoder.setScissorRect(MTLScissorRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y))
    }

    /// Points the shaders to a slot's faces.
    ///
    /// - Parameters:
    ///   - slot: The slot.
    ///   - view: The view's position.
    private func bind(_ slot: FrameSlot, view: Int) {
        arguments.setAddress(slot.vertices.buffer.gpuAddress, index: 0)
        arguments.setAddress(slot.states.buffer.gpuAddress, index: 1)
        arguments.setAddress(slot.uniformAddress(view: view), index: 2)
        arguments.setAddress(slot.materials.buffer.gpuAddress, index: 3)
        arguments.setAddress(slot.address(of: .plain), index: 4)
    }

    /// Draws the 3D view.
    ///
    /// - Parameters:
    ///   - style: How faces are drawn.
    ///   - seeThrough: The view's part of the sorted triangles.
    ///   - hasFloor: Whether the floor has a grid.
    ///   - slot: The frame's slot.
    ///   - encoder: The frame's pass.
    private func drawSolid(
        _ style: FaceStyle, seeThrough: Range<Int>, hasFloor: Bool, slot: FrameSlot,
        in encoder: any MTL4RenderCommandEncoder
    ) {
        encoder.setFrontFacing(.counterClockwise)
        encoder.setCullMode(.back)
        if style != .wireframe {
            encoder.setDepthStencilState(pipelines.nearest)
            draw(slot.solid, 0..<counts.solid, with: pipelines.solid, in: encoder)
            draw(slot.cutOut, 0..<counts.cutOut, with: pipelines.cutOut, in: encoder)
            encoder.setDepthStencilState(pipelines.unhidden)
            draw(slot.seeThrough, seeThrough, with: pipelines.seeThrough, in: encoder)
            drawMarks(slot: slot, in: encoder)
        }
        encoder.setCullMode(.none)
        if hasFloor {
            encoder.setDepthStencilState(pipelines.unhidden)
            encoder.setRenderPipelineState(pipelines.floorGrid)
            encoder.drawPrimitives(primitiveType: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        if style == .wireframe {
            encoder.setDepthStencilState(pipelines.always)
            drawLines(.plain, slot: slot, in: encoder)
        }
        encoder.setDepthStencilState(pipelines.hidden)
        drawLines(.hidden, slot: slot, in: encoder)
        encoder.setDepthStencilState(pipelines.unhidden)
        drawLines(.selected, slot: slot, in: encoder)
    }

    /// Draws a flat view.
    ///
    /// - Parameters:
    ///   - slot: The frame's slot.
    ///   - encoder: The frame's pass.
    private func drawFlat(slot: FrameSlot, in encoder: any MTL4RenderCommandEncoder) {
        encoder.setCullMode(.none)
        encoder.setDepthStencilState(pipelines.always)
        encoder.setRenderPipelineState(pipelines.grid)
        encoder.drawPrimitives(primitiveType: .triangle, vertexStart: 0, vertexCount: 3)
        drawLines(.plain, slot: slot, in: encoder)
        drawLines(.selected, slot: slot, in: encoder)
    }

    /// Draws some triangles.
    ///
    /// - Parameters:
    ///   - buffer: The corners' positions.
    ///   - range: The part of the buffer.
    ///   - pipeline: How to draw them.
    ///   - encoder: The frame's pass.
    private func draw(
        _ buffer: SlotBuffer<UInt32>, _ range: Range<Int>, with pipeline: any MTLRenderPipelineState,
        in encoder: any MTL4RenderCommandEncoder
    ) {
        guard !range.isEmpty else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.drawIndexedPrimitives(
            primitiveType: .triangle, indexCount: range.count, indexType: .uint32,
            indexBuffer: buffer.buffer.gpuAddress + UInt64(range.lowerBound * 4), indexBufferLength: range.count * 4)
    }

    /// Tints the faces that are selected by themselves.
    ///
    /// - Parameters:
    ///   - slot: The frame's slot.
    ///   - encoder: The frame's pass.
    private func drawMarks(slot: FrameSlot, in encoder: any MTL4RenderCommandEncoder) {
        guard markCounts.corners > 0 else { return }
        arguments.setAddress(slot.marks.buffer.gpuAddress, index: 0)
        // Larger depths are nearer: this puts the tint just before the face it lies on.
        encoder.setDepthBias(4, slopeScale: 1, clamp: 0)
        encoder.setRenderPipelineState(pipelines.marks)
        encoder.drawPrimitives(primitiveType: .triangle, vertexStart: 0, vertexCount: markCounts.corners)
        encoder.setDepthBias(0, slopeScale: 0, clamp: 0)
    }

    /// Draws some of the scene's lines.
    ///
    /// - Parameters:
    ///   - choice: Which ones.
    ///   - slot: The frame's slot.
    ///   - encoder: The frame's pass.
    private func drawLines(_ choice: LineChoice, slot: FrameSlot, in encoder: any MTL4RenderCommandEncoder) {
        if choice == .plain || hasSelection { drawLines(slot.lines, count: counts.lines, choice, slot, encoder) }
        if choice != .plain { drawLines(slot.markLines, count: markCounts.lines, choice, slot, encoder) }
    }

    /// Draws some of a buffer's lines.
    ///
    /// - Parameters:
    ///   - buffer: The lines.
    ///   - count: The number of lines in it.
    ///   - choice: Which ones.
    ///   - slot: The frame's slot.
    ///   - encoder: The frame's pass.
    private func drawLines(
        _ buffer: SlotBuffer<SceneLine>, count: Int, _ choice: LineChoice, _ slot: FrameSlot,
        _ encoder: any MTL4RenderCommandEncoder
    ) {
        guard count > 0 else { return }
        arguments.setAddress(buffer.buffer.gpuAddress, index: 0)
        arguments.setAddress(slot.address(of: choice), index: 4)
        encoder.setRenderPipelineState(pipelines.lines)
        encoder.drawPrimitives(primitiveType: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
    }

    /// Sorts what can be seen through from back to front, for each 3D view.
    ///
    /// - Parameter views: The views.
    /// - Returns: The corners' positions, and each view's part of them.
    private func sortSeeThrough(for views: some Collection<ViewDescription>) -> (
        indices: [UInt32], ranges: [Range<Int>]
    ) {
        var indices: [UInt32] = []
        let ranges = views.map { view -> Range<Int> in
            let start = indices.count
            guard case .solid(let camera, let style) = view.content, style != .wireframe else { return start..<start }
            let eye = SIMD3<Float>(camera.position)
            let shown = seeThrough.indices.filter { view.showsHelpers || !seeThrough[$0].isHelper }
            let order = shown.map {
                (index: $0, distance: simd_distance_squared(seeThrough[$0].center, eye))
            }
            for (index, _) in order.sorted(by: { $0.distance > $1.distance }) { indices += seeThrough[index].indices }
            return start..<indices.count
        }
        return (indices, ranges)
    }
}
