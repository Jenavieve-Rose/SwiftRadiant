// SPDX-License-Identifier: GPL-2.0-or-later
import Metal
import RadiantImages

/// The scene's textures on the GPU.
struct TextureStore {
    /// The texture of each material, or `nil` until it is loaded.
    private var textures: [(any MTLTexture)?] = []

    /// The pattern shown for a texture that isn't loaded or is missing.
    private let pattern: any MTLTexture

    /// The textures whose smaller levels the next frame has to make.
    private(set) var unfinished: [any MTLTexture] = []

    /// Makes a store with only the pattern.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - residency: What keeps the renderer's textures in the GPU's reach.
    /// - Throws: ``RendererError`` when the pattern can't be made.
    init(device: any MTLDevice, residency: any MTLResidencySet) throws(RendererError) {
        let side = 64
        var pixels: [UInt8] = []
        for row in 0..<side {
            for column in 0..<side {
                let isLight = (row / 16 + column / 16) % 2 == 0
                pixels += isLight ? [150, 154, 162, 255] : [118, 122, 131, 255]
            }
        }
        pattern = try Self.makeTexture(device: device, label: "Missing", size: SIMD2(side, side), pixels: pixels)
        residency.addAllocation(pattern)
        unfinished = [pattern]
    }

    /// Makes room for a number of materials, each with the pattern.
    ///
    /// - Parameter count: The number.
    /// - Returns: The records of the new ones, and the position of the first.
    mutating func grow(to count: Int) -> BufferPatches<MaterialRecord> {
        var patches = BufferPatches<MaterialRecord>()
        guard count > textures.count else { return patches }
        let record = MaterialRecord(texture: pattern.gpuResourceID, inverseSize: SIMD2(repeating: 1 / 64))
        patches.write(repeatElement(record, count: count - textures.count), at: textures.count)
        textures += Array(repeating: nil, count: count - textures.count)
        return patches
    }

    /// Puts a picture on the GPU.
    ///
    /// - Parameters:
    ///   - image: The picture.
    ///   - material: The material it belongs to.
    ///   - opacity: What the picture's own opacity is multiplied by.
    ///   - label: Its name in Metal's tools.
    ///   - device: The GPU.
    ///   - residency: What keeps the renderer's textures in the GPU's reach. It must be committed afterwards.
    /// - Returns: The material's new record.
    /// - Throws: ``RendererError`` when there is no memory for it.
    mutating func set(
        _ image: RGBAImage, for material: Int, opacity: Float, label: String, device: any MTLDevice,
        residency: any MTLResidencySet
    ) throws(RendererError) -> BufferPatches<MaterialRecord> {
        var patches = BufferPatches<MaterialRecord>()
        guard textures.indices.contains(material), textures[material] == nil, image.width > 0, image.height > 0 else {
            return patches
        }
        let size = SIMD2(image.width, image.height)
        let texture = try Self.makeTexture(device: device, label: label, size: size, pixels: image.pixels)
        residency.addAllocation(texture)
        textures[material] = texture
        unfinished.append(texture)
        let record = MaterialRecord(
            texture: texture.gpuResourceID, inverseSize: 1 / SIMD2<Float>(size), opacity: opacity)
        patches.write(CollectionOfOne(record), at: material)
        return patches
    }

    /// Forgets the unfinished textures, once a frame makes their smaller levels.
    mutating func finishTextures() { unfinished = [] }

    /// Makes a texture whose largest level is filled.
    ///
    /// - Parameters:
    ///   - device: The GPU.
    ///   - label: Its name in Metal's tools.
    ///   - size: The width and height.
    ///   - pixels: The pixels, four bytes each.
    /// - Returns: The texture.
    /// - Throws: ``RendererError`` when there is no memory for it.
    private static func makeTexture(
        device: any MTLDevice, label: String, size: SIMD2<Int>, pixels: [UInt8]
    ) throws(RendererError) -> any MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: size.x, height: size.y, mipmapped: true)
        descriptor.storageMode = .shared
        descriptor.usage = [.shaderRead, .renderTarget]
        guard pixels.count == size.x * size.y * 4, let texture = device.makeTexture(descriptor: descriptor) else {
            throw RendererError("There is no memory for the texture \(label)")
        }
        texture.label = label
        pixels.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            // The count was checked: there are four bytes for each pixel of the region.
            unsafe texture.replace(
                region: MTLRegionMake2D(0, 0, size.x, size.y), mipmapLevel: 0, withBytes: base,
                bytesPerRow: size.x * 4)
        }
        return texture
    }
}
