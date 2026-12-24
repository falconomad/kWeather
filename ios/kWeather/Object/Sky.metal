#include <metal_stdlib>
using namespace metal;

// Stars, rain and snow behind the object. Each one is a small shape whose place follows from the time,
// so nothing has to be remembered or worked out by the processor.

struct SkyInfo {
    float4 size;    // width and height in points, time, sideways lean of the phone
    float4 look;    // 0 stars, 1 rain, 2 snow · wind in km/h · strength of the stars · how many drops or flakes, the last one in part
};

struct SkyPixel {
    float4 position [[position]];
    float2 q;                   // place along and across the shape, in points
    float3 shape [[flat]];      // length, radius, opacity
};

// The clock of the sky starts again after this many seconds. Everything moves a whole number of rounds in that time, so nobody can see it.
constant float skyRound = 3600.0f;
static float wholeRounds(float speed) { return round(speed * skyRound) / skyRound; }

static float skyRandom(float i, float k) { return fract(sin(i * 12.9898f + k * 78.233f) * 4375.85453f); }

vertex SkyPixel skyVertex(uint v [[vertex_id]], uint id [[instance_id]], constant SkyInfo &k [[buffer(0)]]) {
    float i = float(id), time = k.size.z, lean = k.size.w, a = skyRandom(i, 1.0f), b = skyRandom(i, 2.0f), c = skyRandom(i, 3.0f);
    float2 from, tail = float2(0.0f, -0.001f);
    float radius, glow;
    if (k.look.x < 0.5f) {
        from = float2(a, b * 0.75f) * k.size.xy;
        radius = 0.6f + c * 1.1f;
        glow = k.look.z * (0.35f + 0.5f * abs(sin(time * 0.80023347f + c * 9.0f))) * (1.0f - b * 0.525f);
    } else {
        bool snow = k.look.x > 1.5f;
        float near = 0.4f + c * 0.6f, fall = fract(b + time * wholeRounds((snow ? 0.07f : 1.05f) * near));
        float sway = snow ? sin(time * 0.90058989f + i) * 0.02f : 0.0f;
        float across = a + sway + fall * (k.look.y / (snow ? 90.0f : 300.0f) + lean * (snow ? 0.5f : 1.6f));
        from = float2(fract(across), fall * 1.06f - 0.03f) * k.size.xy;
        radius = snow ? 1.0f + near * 2.4f : 0.65f * near;
        glow = snow ? 0.35f + 0.5f * near : 0.16f + 0.22f * near;
        glow *= clamp(k.look.w - i, 0.0f, 1.0f);
        if (!snow) tail = float2(-(k.look.y * 0.06f + lean * 15.0f), -20.0f) * near;
    }
    float reach = length(tail), pad = radius + 1.0f;
    float2 along = tail / reach, side = float2(-along.y, along.x);
    SkyPixel out;
    out.q = float2(v % 2 == 0 ? -pad : reach + pad, v < 2 ? -pad : pad);
    out.shape = float3(reach, radius, glow);
    float2 p = (from + along * out.q.x + side * out.q.y) / k.size.xy;
    out.position = float4(p.x * 2.0f - 1.0f, 1.0f - p.y * 2.0f, 0.0f, 1.0f);
    return out;
}

fragment float4 skyFragment(SkyPixel in [[stage_in]]) {
    float d = length(in.q - float2(clamp(in.q.x, 0.0f, in.shape.x), 0.0f)) - in.shape.y;
    return float4(in.shape.z * (1.0f - smoothstep(-0.4f, 0.5f, d)));
}
