// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SwapBSPFile` in id's common/bspfile.c, with the record layouts of `LoadBsp` in the reference's
// `engine/formats/src/bsp.cpp`
import RadiantBSP
import RadiantFoundation

/// The writers of the records of the lumps for surfaces, the tree, models and lights.
extension BSPFile {
    /// Writes a surface (`dsurface_t`).
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - surface: The surface.
    static func write(_ writer: inout ByteWriter, _ surface: BSPSurface) {
        writer.write(int: surface.shader)
        writer.write(int: surface.fog)
        writer.write(surface.kind.rawValue)
        writer.write(int: surface.firstVertex)
        writer.write(int: surface.vertexCount)
        writer.write(int: surface.firstIndex)
        writer.write(int: surface.indexCount)
        writer.write(int: surface.lightmap)
        writer.write(int: surface.lightmapX)
        writer.write(int: surface.lightmapY)
        writer.write(int: surface.lightmapWidth)
        writer.write(int: surface.lightmapHeight)
        writer.write(vector: surface.lightmapOrigin)
        writer.write(vector: surface.lightmapSVector)
        writer.write(vector: surface.lightmapTVector)
        writer.write(vector: surface.lightmapNormal)
        writer.write(int: surface.patchWidth)
        writer.write(int: surface.patchHeight)
        writer.write(surface.subdivisions)
    }

    /// Writes a leaf (`dleaf_t`).
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - leaf: The leaf.
    static func write(_ writer: inout ByteWriter, _ leaf: BSPLeaf) {
        writer.write(int: leaf.cluster)
        writer.write(int: leaf.area)
        writer.write(intVector: leaf.mins)
        writer.write(intVector: leaf.maxs)
        writer.write(int: leaf.firstLeafSurface)
        writer.write(int: leaf.leafSurfaceCount)
        writer.write(int: leaf.firstLeafBrush)
        writer.write(int: leaf.leafBrushCount)
    }

    /// Writes a node (`dnode_t`).
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - node: The node.
    static func write(_ writer: inout ByteWriter, _ node: BSPNode) {
        writer.write(int: node.plane)
        writer.write(node.children.x)
        writer.write(node.children.y)
        writer.write(intVector: node.mins)
        writer.write(intVector: node.maxs)
    }

    /// Writes a model (`dmodel_t`).
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - model: The model.
    static func write(_ writer: inout ByteWriter, _ model: BSPModel) {
        writer.write(vector: model.mins)
        writer.write(vector: model.maxs)
        writer.write(int: model.firstSurface)
        writer.write(int: model.surfaceCount)
        writer.write(int: model.firstBrush)
        writer.write(int: model.brushCount)
    }

    /// Writes a sphere light (`mapspherel_t`).
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - light: The light.
    static func write(_ writer: inout ByteWriter, _ light: BSPSphereLight) {
        writer.write(vector: light.origin)
        writer.write(vector: light.color)
        writer.write(light.intensity)
        writer.write(int: light.leaf)
        writer.write(flag: light.needsTrace)
        writer.write(flag: light.isSpotLight)
        writer.write(vector: light.spotDirection)
        writer.write(light.spotRadiusByDistance)
    }

    /// Writes a light definition (`dlightdef_t`).
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - definition: The definition.
    static func write(_ writer: inout ByteWriter, _ definition: BSPLightDef) {
        writer.write(int: definition.intensity)
        writer.write(int: definition.angle)
        writer.write(int: definition.lightmapResolution)
        writer.write(flag: definition.twoSided)
        writer.write(flag: definition.linear)
        writer.write(vector: definition.color)
        writer.write(definition.falloff)
        writer.write(definition.backsplashFraction)
        writer.write(definition.backsplashDistance)
        writer.write(definition.subdivide)
        writer.write(flag: definition.autosprite)
    }
}
