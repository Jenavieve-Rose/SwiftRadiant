// SPDX-License-Identifier: GPL-2.0-or-later
public import Metal
public import QuartzCore

/// Where finished frames go: a window's layer, or a texture in memory.
@MainActor
public protocol FrameSurface: AnyObject {
    /// The frame's width and height in pixels, each at least 1.
    var size: SIMD2<Int> { get }

    /// What keeps the surface's textures in the GPU's reach.
    var residencySet: any MTLResidencySet { get }

    /// Changes the size.
    ///
    /// - Parameter size: The new width and height in pixels.
    /// - Throws: ``RendererError`` when a texture can't be made.
    func resize(to size: SIMD2<Int>) throws(RendererError)

    /// Returns the texture for the next frame, and what shows it, or `nil` when the window has none to give.
    func next() -> (texture: any MTLTexture, drawable: (any CAMetalDrawable)?)?
}

/// The layer of a view in a window.
///
/// The view's `CAMetalDisplayLink` hands over a drawable for each refresh, which goes to ``offer(_:)`` before the frame is
/// drawn. Asking the layer for one instead would block the main thread whenever the screen still holds them all.
public final class LayerSurface: FrameSurface {
    /// The layer.
    private let layer: CAMetalLayer

    /// What the next frame is drawn into.
    private var offered: (any CAMetalDrawable)?

    /// The frame's width and height in pixels.
    public private(set) var size: SIMD2<Int> = .one

    /// What keeps the textures in the GPU's reach.
    public var residencySet: any MTLResidencySet { layer.residencySet }

    /// Sets a layer up for the renderer.
    ///
    /// - Parameters:
    ///   - layer: The layer.
    ///   - device: The GPU.
    public init(layer: CAMetalLayer, device: any MTLDevice) {
        self.layer = layer
        layer.device = device
        layer.pixelFormat = Pipelines.pixelFormat
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.framebufferOnly = true
        layer.maximumDrawableCount = 3
        layer.drawableSize = CGSize(width: 1, height: 1)
    }

    /// Takes what the next frame is drawn into.
    ///
    /// - Parameter drawable: One of the layer's, whose size the renderer is resized to before it draws.
    public func offer(_ drawable: any CAMetalDrawable) { offered = drawable }

    /// Notes the size.
    ///
    /// The layer's own is its view's to change, as drawables of the old size can still arrive.
    ///
    /// - Parameter size: The size of the drawable that was offered.
    public func resize(to size: SIMD2<Int>) { self.size = size }

    /// Returns the drawable that was offered, once.
    ///
    /// - Returns: Its texture and the drawable, or `nil` when none was offered since the last frame.
    public func next() -> (texture: any MTLTexture, drawable: (any CAMetalDrawable)?)? {
        defer { offered = nil }
        return offered.map { ($0.texture, $0) }
    }
}

/// A texture whose pixels can be read, for tests and pictures.
public final class MemorySurface: FrameSurface {
    /// The frame's width and height in pixels.
    public private(set) var size: SIMD2<Int>

    /// What keeps the textures in the GPU's reach.
    public let residencySet: any MTLResidencySet

    /// The GPU.
    private let device: any MTLDevice

    /// The texture.
    private var texture: any MTLTexture

    /// Makes a surface.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - size: The width and height in pixels.
    /// - Throws: ``RendererError`` when the texture can't be made.
    public init(device: any MTLDevice, size: SIMD2<Int>) throws(RendererError) {
        self.device = device
        self.size = size
        texture = try Self.makeTexture(device: device, size: size)
        let descriptor = MTLResidencySetDescriptor()
        descriptor.label = "Memory surface"
        do { residencySet = try device.makeResidencySet(descriptor: descriptor) } catch {
            throw RendererError("Couldn't make a surface: \(error.localizedDescription)")
        }
        residencySet.addAllocation(texture)
        residencySet.commit()
    }

    /// The pixels from the top left, blue, green, red and alpha.
    ///
    /// The renderer must be idle: see ``ViewportRenderer/finish()``.
    public var pixels: [UInt8] {
        let rowBytes = size.x * 4
        var pixels = [UInt8](repeating: 0, count: rowBytes * size.y)
        let region = MTLRegionMake2D(0, 0, size.x, size.y)
        pixels.withUnsafeMutableBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            // The array has room for every row of the region.
            unsafe texture.getBytes(base, bytesPerRow: rowBytes, from: region, mipmapLevel: 0)
        }
        return pixels
    }

    /// Makes a texture of another size.
    ///
    /// - Parameter size: The new width and height in pixels.
    /// - Throws: ``RendererError`` when there is no memory for it.
    public func resize(to size: SIMD2<Int>) throws(RendererError) {
        let replacement = try Self.makeTexture(device: device, size: size)
        residencySet.removeAllocation(texture)
        residencySet.addAllocation(replacement)
        residencySet.commit()
        texture = replacement
        self.size = size
    }

    /// Returns the texture.
    ///
    /// - Returns: The texture, and no drawable.
    public func next() -> (texture: any MTLTexture, drawable: (any CAMetalDrawable)?)? { (texture, nil) }

    /// Makes the texture.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - size: The width and height in pixels.
    /// - Returns: The texture.
    /// - Throws: ``RendererError`` when it can't be made.
    private static func makeTexture(device: any MTLDevice, size: SIMD2<Int>) throws(RendererError) -> any MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Pipelines.pixelFormat, width: size.x, height: size.y, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = .renderTarget
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw RendererError("Couldn't make a surface of \(size.x) × \(size.y) pixels")
        }
        return texture
    }
}
