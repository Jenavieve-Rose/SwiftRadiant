// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: PrepareNewLightmap, AllocLMBlock, AllocateLightmapForPatch, AllocateLightmapForSurface and
// AllocateLightmaps, id's q3map/lightmaps.c

/// Places surfaces' lightmap blocks on 128 by 128 pages (`AllocLMBlock`).
struct LightmapAllocator {
    /// A page's size in texels (`LIGHTMAP_WIDTH`, `LIGHTMAP_HEIGHT`).
    static let size = 128

    /// The bytes of one page: `size` by `size` RGB texels.
    ///
    /// The light stage fills them; until then the pages are written black so the file loads.
    static let pageBytes = size * size * 3

    /// The surface flag of a surface without a lightmap (`SURF_NOLIGHTMAP`).
    static let noLightmapFlag: UInt32 = 1 << 10

    /// The pages begun so far; the current page is the last (`numLightmaps`).
    var pageCount = 1

    /// The height used in each column of the current page (`allocated`).
    var columns = [Int](repeating: 0, count: size)

    /// Finds a place for a block, starting a page when the current one is full.
    ///
    /// - Parameters:
    ///   - width: The block's width.
    ///   - height: The block's height.
    /// - Returns: The page and the block's corner.
    mutating func place(width: Int, height: Int) -> (page: Int, x: Int, y: Int) {
        if let spot = allocate(width: width, height: height) { return (pageCount - 1, spot.x, spot.y) }
        columns = [Int](repeating: 0, count: Self.size)
        pageCount += 1
        let spot = allocate(width: width, height: height) ?? (0, 0)
        return (pageCount - 1, spot.x, spot.y)
    }

    /// The lowest place a block fits on the current page, the rightmost of equals, marking it used
    /// (`AllocLMBlock`).
    ///
    /// - Parameters:
    ///   - width: The block's width.
    ///   - height: The block's height.
    /// - Returns: The corner, or nil when the page is full.
    private mutating func allocate(width: Int, height: Int) -> (x: Int, y: Int)? {
        var best = Self.size
        var spot = (x: 0, y: 0)
        var start = 0
        while start <= Self.size - width {
            var highest = 0
            var fits = true
            for column in start..<(start + width) {
                if columns[column] >= best {
                    fits = false
                    break
                }
                highest = max(highest, columns[column])
            }
            if fits {
                spot = (start, highest)
                best = highest
            }
            start += 1
        }
        guard best + height <= Self.size else { return nil }
        for column in spot.x..<(spot.x + width) { columns[column] = best + height }
        return spot
    }
}
