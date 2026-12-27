// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <metal_stdlib>

/// The structures shared with Swift (`Scene/SceneLayouts.swift`), and what every shader of the scene uses.

/// The bit of `SceneVertex::object` that says the texture place counts texels.
constant uint countsTexels = 1u << 31;

/// The bits of `ObjectState::flags`.
constant uint isHidden = 1;
constant uint isSelected = 2;
constant uint isLocked = 4;
constant uint isColored = 8;
constant uint isGuide = 16;

/// A corner of a face.
struct SceneVertex {
    packed_float3 position;
    packed_float2 place;
    uint normal;
    uint object;
    uint material;
};

/// A line of the scene.
struct SceneLine {
    packed_float3 start;
    uint object;
    packed_float3 end;
    uint unused;
};

/// How an object is shown.
struct ObjectState {
    uint flags;
    uint color;
};

/// A texture and how it is drawn.
struct Material {
    metal::texture2d<float> picture;
    float2 inverseSize;
    float opacity;
};

/// What a view's shaders need.
struct ViewUniforms {
    metal::float4x4 clip;
    float4 line;
    float4 accent;
    float4 background;
    float4 grid;
    float4 size;
    float4 flat;
    uint style;
    float hiddenStrength;
    float2 unused;
};

/// The brightness of a face by the direction it looks in.
///
/// Each side of a box gets its own, so that corners can be seen without any light in the map.
inline float shade(float3 normal) {
    float3 parts = normal * normal;
    return parts.x * 0.80 + parts.y * 0.66 + parts.z * (normal.z > 0 ? 1.0 : 0.52);
}
