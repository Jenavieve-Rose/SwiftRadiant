// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `kLumps`, `BspLumpName` and `BspLumpRecordSize` in the reference's `engine/formats/src/bsp.cpp`, and
// the `kBspMax…` limits in its `engine/formats/include/fakk/bsp.h`

/// One of the 20 lumps of a version 12 map, in the order of the file's directory.
///
/// A lump is a table of records or a run of bytes. Each case knows its name, which errors give as their section,
/// the size of its records, and the most records the reference accepts.
///
/// ```swift
/// BSPLump.surfaces.recordSize // 108
/// ```
public enum BSPLump: Int, CaseIterable, Sendable {
    /// The materials (`dshader_t`).
    case shaders
    /// The planes (`dplane_t`).
    case planes
    /// The lightmap pages, 128 by 128 RGB bytes each.
    case lightmaps
    /// The surfaces (`dsurface_t`).
    case surfaces
    /// The vertices of every surface.
    case drawVerts
    /// The vertex indexes of every surface.
    case drawIndexes
    /// The brush numbers of every leaf.
    case leafBrushes
    /// The surface numbers of every leaf.
    case leafSurfaces
    /// The leafs of the tree.
    case leafs
    /// The nodes of the tree.
    case nodes
    /// The sides of every brush.
    case brushSides
    /// The brushes.
    case brushes
    /// The fog volumes.
    case fogs
    /// The models; the first is the world.
    case models
    /// The entity text.
    case entities
    /// The cluster visibility.
    case visibility
    /// The light grid bytes.
    case lightGrid
    /// The sphere lights of entities.
    case entLights
    /// The sphere lights' visibility bytes.
    case entLightsVis
    /// The light definitions of surfaces.
    case lightDefs

    /// The lump's name as errors show it (`BspLumpName`).
    public var name: String {
        switch self {
        case .shaders: "shaders"
        case .planes: "planes"
        case .lightmaps: "lightmaps"
        case .surfaces: "surfaces"
        case .drawVerts: "drawverts"
        case .drawIndexes: "drawindexes"
        case .leafBrushes: "leafbrushes"
        case .leafSurfaces: "leafsurfaces"
        case .leafs: "leafs"
        case .nodes: "nodes"
        case .brushSides: "brushsides"
        case .brushes: "brushes"
        case .fogs: "fogs"
        case .models: "models"
        case .entities: "entities"
        case .visibility: "visibility"
        case .lightGrid: "lightgrid"
        case .entLights: "entlights"
        case .entLightsVis: "entlightsvis"
        case .lightDefs: "lightdefs"
        }
    }

    /// The size in bytes of one record, or 1 for a lump of bytes (`BspLumpRecordSize`).
    public var recordSize: Int {
        switch self {
        case .shaders: 76
        case .planes: 16
        case .surfaces: 108
        case .drawVerts: 44
        case .drawIndexes, .leafBrushes, .leafSurfaces: 4
        case .leafs: 48
        case .nodes: 36
        case .brushSides: 8
        case .brushes: 12
        case .fogs: 72
        case .models: 40
        case .entLights: 56
        case .lightDefs: 52
        case .lightmaps, .entities, .visibility, .lightGrid, .entLightsVis: 1
        }
    }

    /// The most records (or bytes) the reference accepts (`kBspMax…`).
    public var limit: Int {
        switch self {
        case .shaders: 0x400
        case .planes, .nodes, .brushSides, .leafs, .leafSurfaces, .surfaces, .lightDefs: 0x20000
        case .lightmaps, .lightGrid: 0x80_0000
        case .drawVerts, .drawIndexes: 0x8_0000
        case .leafBrushes: 0x4_0000
        case .brushes: 0x8000
        case .fogs: 0x100
        case .models, .entLights: 0x400
        case .entities: 0x4_0000
        case .visibility, .entLightsVis: 0x20_0000
        }
    }
}

/// Where a lump lies in the file, from the directory in the header.
public struct BSPLumpLocation: Equatable, Sendable {
    /// The distance in bytes from the start of the file.
    public let offset: Int

    /// The size in bytes.
    public let length: Int

    /// Creates a location.
    ///
    /// - Parameters:
    ///   - offset: The distance in bytes from the start of the file.
    ///   - length: The size in bytes.
    public init(offset: Int, length: Int) {
        self.offset = offset
        self.length = length
    }
}
