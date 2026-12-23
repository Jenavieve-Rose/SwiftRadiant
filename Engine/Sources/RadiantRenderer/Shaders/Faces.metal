// SPDX-License-Identifier: GPL-2.0-or-later
#include "Layouts.h"
using namespace metal;

/// A corner on its way to the fragments.
struct FaceVarying {
    float4 position [[position]];
    float2 place;
    float3 normal;
    float opacity [[flat]];
    float4 color [[flat]];
    uint material [[flat]];
    uint flags [[flat]];
};

/// Puts a corner in the view.
vertex FaceVarying faceVertex(
    uint index [[vertex_id]],
    device const SceneVertex *vertices [[buffer(0)]],
    device const ObjectState *states [[buffer(1)]],
    constant ViewUniforms &view [[buffer(2)]],
    device const Material *materials [[buffer(3)]])
{
    SceneVertex corner = vertices[index];
    ObjectState state = states[corner.object & ~countsTexels];
    FaceVarying out;
    // A triangle whose corners are all at one point is dropped.
    out.position = state.flags & isHidden ? float4(0) : view.clip * float4(corner.position, 1);
    float4 packed = unpack_snorm4x8_to_float(corner.normal);
    out.normal = packed.xyz;
    out.opacity = packed.w;
    out.place = corner.object & countsTexels ? corner.place * materials[corner.material].inverseSize
                                             : float2(corner.place);
    out.color = unpack_unorm4x8_to_float(state.color);
    out.material = corner.material;
    out.flags = state.flags;
    return out;
}

/// The colour of a face before its edges with the background.
static float4 faceColor(FaceVarying in, constant ViewUniforms &view, device const Material *materials) {
    constexpr sampler repeating(filter::linear, mip_filter::linear, address::repeat, max_anisotropy(8));
    float4 color = in.color;
    if (in.material != 0) {
        texture2d<float> picture = materials[in.material].picture;
        // The smallest level is the picture's average colour.
        color = view.style == 1 ? float4(picture.sample(repeating, in.place, level(16)).rgb, 1)
                                : picture.sample(repeating, in.place);
    }
    color.rgb *= shade(normalize(in.normal));
    if (in.flags & isSelected) { color.rgb = mix(color.rgb, view.accent.rgb, 0.28); }
    return color;
}

/// Draws a solid face.
fragment float4 solidFragment(
    FaceVarying in [[stage_in]],
    constant ViewUniforms &view [[buffer(2)]],
    device const Material *materials [[buffer(3)]])
{
    return float4(faceColor(in, view, materials).rgb, 1);
}

/// Draws a face whose picture has holes.
fragment float4 cutOutFragment(
    FaceVarying in [[stage_in]],
    constant ViewUniforms &view [[buffer(2)]],
    device const Material *materials [[buffer(3)]])
{
    float4 color = faceColor(in, view, materials);
    if (color.a < 0.5) { discard_fragment(); }
    return float4(color.rgb, 1);
}

/// Draws a face that can be seen through.
fragment float4 seeThroughFragment(
    FaceVarying in [[stage_in]],
    constant ViewUniforms &view [[buffer(2)]],
    device const Material *materials [[buffer(3)]])
{
    float4 color = faceColor(in, view, materials);
    float alpha = color.a * min(in.opacity, materials[in.material].opacity);
    if (in.material == 0) {
        // The side of an entity's box: faint, with a line along its edges.
        float2 distance = min(in.place, 1 - in.place) / max(fwidth(in.place), 1e-6);
        alpha = mix(alpha, color.a, saturate(view.size.z * 1.5 + 0.5 - min(distance.x, distance.y)));
    }
    return float4(color.rgb * alpha, alpha);
}

/// Tints a face that is selected by itself, over what was drawn of it.
fragment float4 markFragment(FaceVarying in [[stage_in]], constant ViewUniforms &view [[buffer(2)]]) {
    return float4(view.accent.rgb, 1) * 0.36;
}
