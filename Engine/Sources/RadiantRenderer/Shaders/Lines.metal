// SPDX-License-Identifier: GPL-2.0-or-later
#include "Layouts.h"
using namespace metal;

/// Which lines a draw shows.
enum LineChoice : uint {
    /// Those of objects that aren't selected.
    plainLines = 0,
    /// Those of selected objects, where nothing hides them.
    selectedLines = 1,
    /// Those of selected objects, where something does.
    hiddenLines = 2,
};

/// A corner of a line's rectangle on its way to the fragments.
struct LineVarying {
    float4 position [[position]];
    float4 color [[flat]];
};

/// Makes a rectangle of the line's width around each line.
vertex LineVarying lineVertex(
    uint corner [[vertex_id]], uint index [[instance_id]],
    device const SceneLine *lines [[buffer(0)]],
    device const ObjectState *states [[buffer(1)]],
    constant ViewUniforms &view [[buffer(2)]],
    constant uint &choice [[buffer(4)]])
{
    SceneLine line = lines[index];
    ObjectState state = states[line.object];
    LineVarying out;
    out.position = float4(0);
    out.color = float4(0);
    bool isChosen = bool(state.flags & isSelected) == (choice != plainLines);
    if (state.flags & isHidden || !isChosen) { return out; }

    float4 start = view.clip * float4(line.start, 1);
    float4 end = view.clip * float4(line.end, 1);
    // Cut off what lies behind the viewer: it has no place in the view.
    const float nearest = 0.01;
    if (start.w < nearest && end.w < nearest) { return out; }
    if (start.w < nearest) { start = mix(start, end, (nearest - start.w) / (end.w - start.w)); }
    if (end.w < nearest) { end = mix(end, start, (nearest - end.w) / (start.w - end.w)); }

    float2 halfSize = view.size.xy * 0.5;
    float2 along = (end.xy / end.w - start.xy / start.w) * halfSize;
    float length2 = dot(along, along);
    if (length2 < 1e-8) { return out; }
    along *= rsqrt(length2);
    float width = view.size.z * (choice == plainLines ? 1.0 : 1.8);
    float2 across = float2(-along.y, along.x);
    bool isEnd = corner & 1;
    float2 offset = (across * (corner & 2 ? 0.5 : -0.5) + along * (isEnd ? 0.5 : -0.5)) * width;
    float4 place = isEnd ? end : start;
    place.xy += offset / halfSize * place.w;
    // A little nearer than the faces it borders on.
    place.z *= 1.0006;
    out.position = place;

    float4 color = state.flags & isColored ? unpack_unorm4x8_to_float(state.color) : view.line;
    if (state.flags & isLocked) { color.rgb = mix(view.background.rgb, color.rgb, 0.4); }
    if (choice != plainLines && !(state.flags & isGuide)) { color = view.accent; }
    float strength = choice == hiddenLines ? view.hiddenStrength : 1.0;
    if (state.flags & isGuide) { strength *= color.a; }
    out.color = float4(color.rgb * strength, strength);
    return out;
}

/// Fills a line.
fragment float4 lineFragment(LineVarying in [[stage_in]]) {
    return in.color;
}
