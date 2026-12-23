// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: Mod_LoadBrushModel, Mod_LoadTextures and Mod_LoadTexinfo, id's WinQuake model.c, with bspfile.h
import RadiantFoundation

extension StillModel {
    /// Decodes a Quake version 29 BSP used as a model, such as the health box `maps/b_bh25.bsp`.
    ///
    /// Only the faces of model 0 are read, one surface for each picture they use, with the first mip of the
    /// picture the file holds. A face whose picture is missing has the skin ``Skin/none``.
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - file: The file's path, for errors.
    /// - Throws: ``MalformedDataError`` when the file is not version 29 or refers to what it doesn't hold.
    public init(brushModel bytes: [UInt8], file: String) throws(MalformedDataError) {
        let map = try BrushModelLumps(bytes: bytes, file: file)
        var surfaces: [Int: Surface] = [:]
        for face in try map.worldFaces() {
            let info = try map.textureInfo(face.textureInfo)
            var surface: Surface
            if let existing = surfaces[info.texture] {
                surface = existing
            } else {
                surface = try map.surface(forTexture: info.texture)
            }
            try map.append(face, info: info, to: &surface)
            surfaces[info.texture] = surface
        }
        try self.init(checking: surfaces.sorted { $0.key < $1.key }.map(\.value), file: file)
    }
}
