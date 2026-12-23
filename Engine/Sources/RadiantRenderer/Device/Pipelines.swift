// SPDX-License-Identifier: GPL-2.0-or-later
import Metal

/// Everything that says how to draw, made once when the renderer is set up.
struct Pipelines {
    /// The format of finished frames.
    ///
    /// Colours are blended as the games do it, without going through linear light.
    static let pixelFormat = MTLPixelFormat.bgra8Unorm

    /// The format of depth, whose larger values are nearer.
    static let depthFormat = MTLPixelFormat.depth32Float

    /// The number of samples of each pixel.
    static let sampleCount = 4

    /// Draws solid faces.
    let solid: any MTLRenderPipelineState

    /// Draws faces with holes.
    let cutOut: any MTLRenderPipelineState

    /// Draws faces that can be seen through.
    let seeThrough: any MTLRenderPipelineState

    /// Tints the faces that are selected by themselves.
    let marks: any MTLRenderPipelineState

    /// Draws lines.
    let lines: any MTLRenderPipelineState

    /// Draws a flat view's background and grid.
    let grid: any MTLRenderPipelineState

    /// Draws the grid on a 3D view's floor.
    let floorGrid: any MTLRenderPipelineState

    /// Draws what is nearest and remembers it.
    let nearest: any MTLDepthStencilState

    /// Draws what isn't behind anything and doesn't remember it.
    let unhidden: any MTLDepthStencilState

    /// Draws only what is behind something.
    let hidden: any MTLDepthStencilState

    /// Draws everything.
    let always: any MTLDepthStencilState

    /// Makes the pipelines.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - library: The module's shaders.
    ///   - compiler: What compiles them.
    /// - Throws: ``RendererError`` when one can't be made.
    init(device: any MTLDevice, library: any MTLLibrary, compiler: any MTL4Compiler) throws(RendererError) {
        func pipeline(
            _ label: String, _ vertex: String, _ fragment: String, isBlended: Bool = false
        ) throws(RendererError) -> any MTLRenderPipelineState {
            let descriptor = MTL4RenderPipelineDescriptor()
            descriptor.label = label
            descriptor.vertexFunctionDescriptor = Self.function(vertex, in: library)
            descriptor.fragmentFunctionDescriptor = Self.function(fragment, in: library)
            descriptor.rasterSampleCount = Self.sampleCount
            descriptor.inputPrimitiveTopology = .triangle
            let color = descriptor.colorAttachments[0]
            color?.pixelFormat = Self.pixelFormat
            if isBlended {
                color?.blendingState = .enabled
                color?.sourceRGBBlendFactor = .one
                color?.sourceAlphaBlendFactor = .one
                color?.destinationRGBBlendFactor = .oneMinusSourceAlpha
                color?.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            do { return try compiler.makeRenderPipelineState(descriptor: descriptor) } catch {
                throw RendererError("Couldn't compile \(label): \(error.localizedDescription)")
            }
        }
        func depth(_ compare: MTLCompareFunction, writes: Bool) throws(RendererError) -> any MTLDepthStencilState {
            let descriptor = MTLDepthStencilDescriptor()
            descriptor.depthCompareFunction = compare
            descriptor.isDepthWriteEnabled = writes
            guard let state = device.makeDepthStencilState(descriptor: descriptor) else {
                throw RendererError("Couldn't make a depth state")
            }
            return state
        }
        solid = try pipeline("Solid faces", "faceVertex", "solidFragment")
        cutOut = try pipeline("Faces with holes", "faceVertex", "cutOutFragment")
        seeThrough = try pipeline("See-through faces", "faceVertex", "seeThroughFragment", isBlended: true)
        marks = try pipeline("Marked faces", "faceVertex", "markFragment", isBlended: true)
        lines = try pipeline("Lines", "lineVertex", "lineFragment", isBlended: true)
        grid = try pipeline("Grid", "gridVertex", "gridFragment")
        floorGrid = try pipeline("Floor grid", "floorVertex", "floorFragment", isBlended: true)
        nearest = try depth(.greater, writes: true)
        unhidden = try depth(.greaterEqual, writes: false)
        hidden = try depth(.less, writes: false)
        always = try depth(.always, writes: false)
    }

    /// Names a shader function.
    ///
    /// - Parameters:
    ///   - name: The function's name.
    ///   - library: The library that holds it.
    /// - Returns: The function's descriptor.
    private static func function(_ name: String, in library: any MTLLibrary) -> MTL4LibraryFunctionDescriptor {
        let descriptor = MTL4LibraryFunctionDescriptor()
        descriptor.name = name
        descriptor.library = library
        return descriptor
    }
}
