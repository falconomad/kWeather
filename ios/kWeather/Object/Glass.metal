#include <metal_stdlib>
using namespace metal;

// Water drops on the glass of the phone. Only the few pixels under a drop are ever drawn.

struct GlassDrop {
    float4 place;   // centre x, y, radius and stretch, in points
    float4 look;    // opacity, seed, direction it runs in (0 is straight down)
};

struct GlassScene {
    float4 size;    // width and height in points
    float4 top;     // sky colours
    float4 bottom;
};

struct GlassPixel {
    float4 position [[position]];
    float2 q;       // place inside the drop, -1.3...1.3
    float2 seat;    // place on the screen, 0...1
    float3 look [[flat]];
};

vertex GlassPixel glassVertex(uint v [[vertex_id]], uint i [[instance_id]],
                              constant GlassDrop *drops [[buffer(0)]], constant GlassScene &scene [[buffer(1)]]) {
    float2 corner = float2(float(v % 2), float(v / 2)) * 2.0f - 1.0f;
    GlassDrop d = drops[i];
    GlassPixel out;
    out.q = corner * 1.3f;
    float2 o = out.q * d.place.z * float2(1.0f, d.place.w);
    float c = cos(d.look.z), s = sin(d.look.z);
    float2 p = d.place.xy + float2(o.x * c - o.y * s, o.x * s + o.y * c);
    out.seat = p / scene.size.xy;
    out.position = float4(out.seat.x * 2.0f - 1.0f, 1.0f - out.seat.y * 2.0f, 0.0f, 1.0f);
    out.look = d.look.xyz;
    return out;
}

static float4 glassColour(float2 q, float2 seat, float3 look, float3 top, float3 bottom, float soft) {
    // No two drops are perfectly round, and gravity makes them heavier below.
    float a = atan2(q.y, q.x), seed = look.y * 6.28f;
    float wobble = 1.0f + 0.055f * sin(a * 2.0f + seed) + 0.040f * sin(a * 3.0f + seed * 1.7f);
    q.x *= 1.0f + 0.10f * (0.0f - q.y);
    float r = length(q) * wobble;
    float inside = 1.0f - smoothstep(1.0f - soft, 1.0f + soft, r);
    // The shape follows the way it runs, the light always comes from above.
    float c0 = cos(look.z), s0 = sin(look.z);
    q = float2(q.x * c0 - q.y * s0, q.x * s0 + q.y * c0);

    // Surface of a flat bead of water.
    float slope = clamp(r, 0.0f, 1.0f);
    float2 lean = q / max(length(q), 0.001f) * pow(slope, 2.2f);
    // A bead works like a fisheye lens: it shows the whole sky, upside down.
    float seen = clamp(1.0f - seat.y * 0.35f - 0.32f - lean.y * 0.55f, 0.0f, 1.0f);
    float3 c = mix(top * 0.80f, mix(bottom, float3(1.0f), 0.35f), smoothstep(0.05f, 0.95f, 1.0f - seen));
    float edge = smoothstep(0.62f, 1.0f, slope);
    c *= 1.0f - 0.30f * edge * (1.0f - smoothstep(-0.9f, 0.5f, q.y / max(slope, 0.01f)));
    float glint = exp(-dot(q - float2(-0.34f, -0.42f), q - float2(-0.34f, -0.42f)) * 26.0f);
    float belly = smoothstep(0.55f, 0.92f, slope) * (1.0f - smoothstep(0.92f, 1.0f, slope)) * smoothstep(0.35f, 1.0f, q.y);
    c = mix(c, float3(1.0f), clamp(glint * 1.1f + belly * 0.75f, 0.0f, 1.0f));
    float alpha = inside * clamp(0.30f + 0.50f * edge + glint + belly * 0.6f, 0.0f, 1.0f);

    // A hint of shadow on the screen below the bead.
    float2 below = q - float2(0.0f, 0.10f);
    float shadow = (1.0f - smoothstep(0.75f, 1.25f, length(below))) * 0.13f * (1.0f - inside);
    return float4(c * alpha, alpha + shadow) * look.x;
}

fragment float4 glassFragment(GlassPixel in [[stage_in]], constant GlassScene &scene [[buffer(0)]]) {
    float soft = max(length(float2(dfdx(in.q.x), dfdy(in.q.y))), 0.004f);
    return glassColour(in.q, in.seat, in.look, scene.top.xyz, scene.bottom.xyz, soft);
}
