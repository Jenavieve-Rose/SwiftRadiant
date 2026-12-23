// SPDX-License-Identifier: GPL-2.0-or-later
#include "Layouts.h"
using namespace metal;

/// A corner of the triangle that covers a view.
struct GridVarying {
    float4 position [[position]];
    /// The place in the map.
    float2 place;
};

/// Covers the view with one triangle.
vertex GridVarying gridVertex(uint index [[vertex_id]], constant ViewUniforms &view [[buffer(2)]]) {
    float2 corner = float2(index == 1 ? 3 : -1, index == 2 ? 3 : -1);
    GridVarying out;
    out.position = float4(corner, 0, 1);
    out.place = view.flat.xy + corner * view.size.xy * 0.5 / view.flat.z;
    return out;
}

/// How much of a pixel the lines of one step cover.
static float lines(float2 place, float step, float scale, float width) {
    float2 distance = abs(place - round(place / step) * step) * scale;
    float2 cover = saturate(width * 0.5 + 0.5 - distance);
    return max(cover.x, cover.y);
}

/// Draws the background with the grid: fine lines, stronger ones at 8 steps, and the map's axes.
///
/// Lines that would lie closer than a few points fade out, and the next coarser ones take over.
fragment float4 gridFragment(GridVarying in [[stage_in]], constant ViewUniforms &view [[buffer(2)]]) {
    float scale = view.flat.z;
    float step = view.flat.w;
    float width = view.size.z;
    float3 color = view.background.rgb;
    float strengths[3] = { 0.35, 0.65, 1.0 };
    for (int level = 0; level < 3; level++) {
        float gap = step * scale / view.size.w;
        float shown = saturate((gap - 4.0) / 6.0) * strengths[level] * view.grid.w;
        color = mix(color, view.grid.rgb, lines(in.place, step, scale, width) * shown);
        step *= 8;
    }
    float2 axes = saturate(width * 0.5 + 0.5 - abs(in.place) * scale);
    color = mix(color, view.grid.rgb, max(axes.x, axes.y) * saturate(view.grid.w * 1.6));
    return float4(color, 1);
}
