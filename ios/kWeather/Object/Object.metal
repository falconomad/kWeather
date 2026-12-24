#include <metal_stdlib>
using namespace metal;

// The living object. Nothing here is an image: every pixel is worked out from maths at the
// screen's own resolution, so it stays sharp at any size and any shape can melt into any other.
//
// Three materials only: light (sun, lightning), vapour (cloud, fog) and water (rain, ice).
// The fourth number of a colour says which one a surface is made of:
//   below 0 moon rock · 0...1 satin, by gloss · 2 vapour · 3 water · 4 light

struct Uniforms {
    float4 frame;   // width in pixels, time, spin, morph 0...1
    float4 state;   // kick, humidity level, dial angle, daylight
    float4 air;     // lightning, wetness, wind, cloud cover
    float4 pose;    // form A, form B, yaw, pitch
    float4 top;     // sky colours
    float4 bottom;
    float4 moon;    // direction of the light on the moon
    float4 poke;    // finger position and strength
    float4 stage;   // object centre x, y and half size in pixels, height of the waterline (-99: none)
    float4 fold;    // squeeze across, squeeze down, ice on the water
    float4 light;   // where the finger has moved the sun or the moon, x and y, and how far the sun has set (0...1)
    float4 screen;  // width, height and corner radius of the screen in pixels, pixels per point
    float4 slot;    // where the fold cuts the object off while it slips in or out: left and right limit in pixels
                    // z: 1 for a small preview, w: 1 when the light of the room is drawn by lightFragment
    float4 mood;    // heat, charge before a lightning strike, shape of the bolt (0...1), 1 for a list icon without glow
};

static float random(float x) { return fract(sin(x * 91.7f) * 43758.5f); }

static float hash(float3 p) {
    p = fract(p * 0.1031f);
    p += dot(p, p.zyx + 31.32f);
    return fract((p.x + p.y) * p.z);
}

// What a face shows. Every value runs from 0 to 1 and they can be mixed.
struct Mood { float open, joy, anger, sad, sleep, wow, even; };

struct Shape {
    Uniforms u;
    float4 fall[6]; // the falling drops: place across, height, depth and size. Worked out once for each picture.
    bool dry;       // leaves the drops out where they can't matter
    float4 C;       // colour and gloss of the last point measured. Gloss below 0 means moon.

    float time() { return u.frame.y; }
    float spin() { return u.frame.z; }
    float kick() { return u.state.x; }
    bool lake() { return u.stage.w > -9.0f; }

    // Building blocks
    float2 turn(float2 v, float a) { float c = cos(a), s = sin(a); return float2(v.x * c - v.y * s, v.x * s + v.y * c); }
    float wrap(float x, float y) { return x - y * floor(x / y); }
    float melt(float a, float b, float k) { float h = max(k - abs(a - b), 0.0f) / k; return min(a, b) - h * h * k * 0.25f; }
    float carve(float a, float b, float k) { return -melt(-a, -b, k); }
    float capsule(float3 p, float3 a, float3 b, float r) {
        float3 q = p - a, l = b - a;
        return length(q - l * clamp(dot(q, l) / dot(l, l), 0.0f, 1.0f)) - r;
    }
    float ellipsoid(float3 p, float3 r) { float k = length(p / r), m = length(p / (r * r)); return k * (k - 1.0f) / max(m, 1e-4f); }

    // Joins another part, blending both its surface and its colour. Returns the new distance.
    float add(float d, float e, float4 colour, float k) {
        C = mix(C, colour, clamp(0.5f + 0.5f * (d - e) / k, 0.0f, 1.0f));
        return melt(d, e, k);
    }

    // Weather forms
    // How much of a form is on screen right now, while two of them melt.
    float share(int form) {
        float m = smoothstep(0.0f, 1.0f, u.frame.w);
        return (int(u.pose.y) == form ? m : 0.0f) + (int(u.pose.x) == form ? 1.0f - m : 0.0f);
    }

    // Centre and radius of the sun or moon in the scene.
    float3 sunAt(bool behindCloud) {
        float3 c = behindCloud ? float3(mix(0.20f, 0.44f, u.air.w), mix(0.24f, 0.42f, u.air.w), -0.50f) : float3(0.0f);
        // Too hot: it trembles with anger, in short fits.
        float fit = u.mood.x * smoothstep(0.55f, 0.75f, sin(time() * 1.3f)) * 0.012f;
        return c + float3(u.light.x + fit * sin(time() * 47.0f), u.light.y, 0.0f);
    }
    // The same place after the whole scene has been turned, where the eye sees it.
    float3 sunSeen(bool behindCloud) {
        float3 c = sunAt(behindCloud);
        c.yz = turn(c.yz, -u.pose.w);
        c.xz = turn(c.xz, -u.pose.z);
        return c;
    }
    float sunSize(bool behindCloud) { return (behindCloud ? mix(0.52f, 0.40f, u.air.w) : 0.50f) * (1.0f + kick() * 0.10f); }

    // The sun: a ball, and a ring of rays that float around it. A wave runs through them all the time,
    // a tap throws them outwards, and heat makes them long and sharp.
    float sun(float3 p, bool behindCloud) {
        float R = sunSize(behindCloud), heat = u.mood.x;
        float3 q = (p - sunAt(behindCloud)) / R;
        C = float4(0.0f, 0.0f, 0.0f, 4.0f);
        float d = length(q) - 1.0f;
        float w = 6.2832f / 14.0f, a = atan2(q.y, q.x) + time() * 0.07f, id = floor(a / w);
        a = wrap(a, w) - w * 0.5f;
        float l = length(q.xy), odd = wrap(id + 14.0f, 2.0f);
        float wave = 0.5f + 0.5f * sin(time() * (2.1f + 2.5f * heat) - id * w * 2.0f);
        float start = 1.24f + 0.05f * wave + 0.22f * max(kick(), 0.0f);
        float size = mix(0.26f, 0.09f, odd) + 0.12f * wave + 0.16f * heat + 0.22f * max(kick(), 0.0f);
        float2 g = float2(cos(a) * l - start, sin(a) * l);
        float k = clamp(g.x / size, 0.0f, 1.0f);
        float ray = length(float3(g.x - k * size, g.y, q.z)) - mix(mix(0.135f, 0.095f, odd), mix(0.075f, 0.012f, heat), k);
        if (ray < d) { d = ray; C = float4(k, 0.0f, 0.0f, 4.2f); }
        return d * R * 0.88f;
    }

    // The same turning and squeezing as in `distance`, to find a place on the object itself.
    float3 local(float3 p) {
        // iPhone Duo: the closing hinge presses the object together, and it bulges the other way.
        p.x *= (1.0f + u.fold.x * 0.95f) / (1.0f + u.fold.y * 0.25f);
        p.y *= (1.0f + u.fold.y * 0.75f) / (1.0f + u.fold.x * 0.28f);
        float q = 1.0f + kick() * 0.10f;
        p.y *= q;
        p.xz = p.xz / sqrt(q);
        p.xz = turn(p.xz, u.pose.z);
        p.yz = turn(p.yz, u.pose.w);
        return p;
    }

    // 1 for `hold` seconds out of every `every`, with soft ends.
    float now_and_then(float every, float hold, float shift) {
        float t = wrap(time() + shift, every);
        return smoothstep(0.0f, 0.5f, t) * (1.0f - smoothstep(hold - 0.5f, hold, t));
    }

    Mood mood(int form) {
        float t = time(), touched = smoothstep(0.10f, 0.40f, abs(kick())), wet = u.air.y, flash = u.air.x;
        float beat = wrap(t, 4.7f), again = wrap(t + 2.1f, 11.3f);
        float blink = max(exp(-pow((beat - 4.3f) * 13.0f, 2.0f)), exp(-pow((again - 3.0f) * 13.0f, 2.0f)));
        Mood m = { 1.0f - blink, touched, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f };
        if (form < 2) {                                             // sun: happy, or furious when it is too hot
            m.anger = u.mood.x;
            m.joy = touched * (1.0f - u.mood.x);
            m.wow = touched * u.mood.x;
            m.open *= 1.0f - 0.72f * smoothstep(0.05f, 0.75f, u.light.z);
        } else if (form == 2) {                                     // cloud: neither glad nor sad, dozes off now and then
            m.even = 1.0f;
            m.joy = 0.0f;
            m.wow = touched;
            m.sleep = now_and_then(13.0f, 4.5f, 6.0f) * (1.0f - touched);
            m.open *= 0.88f;
        } else if (form == 3) {                                     // rain: a little sad, screwed up when it pours
            m.sad = smoothstep(0.34f, 0.40f, wet) * (1.0f - touched);
            m.open *= 1.0f - 0.55f * smoothstep(0.65f, 0.95f, wet);
        } else if (form == 4) {                                     // storm: holds its breath, then shouts
            m.anger = 1.0f;
            m.joy = 0.0f;
            m.open *= 1.0f - 0.90f * u.mood.y;
            m.wow = smoothstep(0.15f, 0.45f, flash);
        } else if (form == 5) {                                     // snow: warm and sleepy
            float awake = now_and_then(9.0f, 3.4f, 0.0f);
            m.sleep = (1.0f - awake) * (1.0f - touched);
            m.open *= 0.62f;
        } else if (form == 6) {                                     // wind: can hardly believe it
            m.wow = smoothstep(0.50f, 0.85f, abs(u.air.z));
            m.joy = max(touched, smoothstep(0.10f, 0.25f, abs(u.air.z)) * now_and_then(7.0f, 3.0f, 0.0f)) * (1.0f - m.wow);
        } else if (form == 7) {                                     // fog: yawns
            m.wow = now_and_then(9.0f, 2.2f, 4.0f) * (1.0f - touched);
            m.sleep = m.wow;
            m.open *= 0.55f;
        } else if (form < 10) {                                     // moon: asleep, until someone wakes it
            m.sleep = 1.0f - touched;
            m.wow = touched;
            m.joy = 0.0f;
        } else if (form == 10) {                                    // humidity: thirsty when the air is dry
            m.sad = (1.0f - smoothstep(0.22f, 0.42f, u.state.y)) * (1.0f - touched);
            m.joy = max(touched, smoothstep(0.72f, 0.88f, u.state.y) * now_and_then(6.0f, 3.0f, 0.0f));
        } else {                                                    // pressure: the glass falls, and so does its face
            m.sad = (1.0f - smoothstep(-0.9f, -0.3f, u.state.z)) * (1.0f - touched);
            m.joy = max(touched, smoothstep(0.5f, 1.1f, u.state.z) * now_and_then(6.0f, 3.0f, 0.0f));
        }
        return m;
    }

    // Where a point on the object lies on its face. z is above 0 on the side with the face.
    float3 head(int form, float3 p) {
        float t = time(), idle = sin(t * 0.37f) * sin(t * 0.23f + 1.0f);
        float2 look = float2(idle * 0.30f, 0.05f * sin(t * 0.5f));
        if (form == 2 || form == 3 || form == 4) {
            float size = form == 2 ? 1.06f : 0.96f;
            p = (p - float3(0.0f, form == 2 ? 0.0f : 0.40f, 0.0f)) / size;
            p.x -= u.air.z * (p.y * 0.30f + 0.05f * sin(t * 2.4f));
            return float3((p.xy - float2(0.01f + look.x * 0.16f, -0.085f + look.y)) / 0.66f, p.z);
        }
        if (form == 10) return float3((p.xy - float2(look.x * 0.16f, -0.30f + look.y)) / 0.80f, p.z);
        float3 c = float3(0.0f), sun = float3(u.light.xy, 0.0f);
        float r = 1.0f;
        if (form < 2) {
            c = sunAt(form == 1); r = sunSize(form == 1);
            look += clamp(u.light.xy * 1.25f, -0.6f, 0.6f) + float2(0.0f, form == 1 ? 0.30f : 0.0f);
        }
        if (form == 5) { c = float3(0.0f, 0.20f, 0.06f); r = 0.40f; look *= 0.5f; }
        if (form == 6) { c = float3(0.0f, 0.12f, 0.06f); r = 0.24f; }
        if (form == 7) { c = float3(0.0f, 0.22f + kick() * 0.05f, 0.0f); r = 0.52f; }
        if (form == 8) { c = sun; r = 0.756f; look = float2(0.10f, -0.10f + 0.03f * sin(t * 0.9f)) + u.light.xy * 1.2f; }
        if (form == 9) { c = float3(0.36f, 0.34f, -0.50f) + sun; r = 0.504f; look = float2(0.0f, 0.28f) + u.light.xy * 1.2f; }
        if (form == 11) { c = float3(0.0f, 0.0f, 0.02f); r = 0.30f; }
        p = (p - c) / r;
        p.xz = turn(p.xz, look.x);
        p.yz = turn(p.yz, look.y);
        return p;
    }

    float line2(float2 p, float2 a, float2 b, float r) {
        float2 q = p - a, l = b - a;
        return length(q - l * clamp(dot(q, l) / dot(l, l), 0.0f, 1.0f)) - r;
    }

    // A line bent into part of a circle, with round ends. It opens downwards and reaches `reach` radians to each side.
    float bow(float2 p, float radius, float reach, float r) {
        p.x = abs(p.x);
        float2 end = float2(sin(reach), cos(reach));
        return (end.y * p.x > end.x * p.y ? length(p - end * radius) : abs(length(p) - radius)) - r;
    }

    // One face for the whole cast. Returns how much is eye, mouth or brow, the light in the eyes, and the blush.
    float3 face(float2 q, Mood m, float soft) {
        float2 e = float2(abs(q.x) - 0.235f, q.y - 0.045f);
        float open = max(0.07f, m.open);
        float2 r = float2(0.072f + 0.010f * m.wow, 0.125f * open * (1.0f + 0.12f * m.wow));
        float k = length(e / r), eye = (k - 1.0f) * k / max(length(e / (r * r)), 0.001f);
        // Lids: slanting inwards when angry, outwards when sad.
        eye = mix(eye, max(eye, (e.y - 0.030f - e.x * 0.62f) * 0.85f), m.anger);
        eye = mix(eye, max(eye, (e.y - 0.060f + e.x * 0.50f) * 0.89f), m.sad);
        // Delighted eyes are arches, sleeping eyes are the same arches upside down.
        float arch = bow(e + float2(0.0f, 0.045f), 0.085f, 1.15f, 0.019f);
        float shut = bow(float2(e.x, 0.045f - e.y), 0.085f, 1.10f, 0.017f);
        eye = mix(mix(eye, shut, m.sleep), arch, m.joy);
        float brow = line2(e, float2(-0.095f, 0.105f), float2(0.085f, 0.205f), 0.022f) + (1.0f - m.anger) * 0.08f;
        brow = min(brow, line2(e, float2(-0.070f, 0.225f), float2(0.075f, 0.175f), 0.014f) + (1.0f - m.sad) * 0.08f);
        // Mouth: a smile, a laugh, a frown, a straight line or an O.
        float2 a = float2(q.x, q.y + 0.085f), b = float2(q.x, q.y + 0.235f);
        float mouth = bow(float2(a.x, -a.y), 0.105f, 0.92f, 0.0145f);
        mouth = mix(mouth, max(length(a + float2(0.0f, 0.045f)) - 0.105f, a.y + 0.045f), m.joy);
        mouth = mix(mouth, bow(b, 0.100f, 0.95f, 0.0145f), max(m.sad, m.anger));
        mouth = mix(mouth, line2(q, float2(-0.062f, -0.172f), float2(0.062f, -0.172f), 0.0145f), m.even);
        float2 o = float2(q.x, q.y + 0.165f) / float2(0.058f, 0.072f);
        mouth = mix(mouth, (length(o) - 1.0f) * 0.06f, m.wow);
        float dark = 1.0f - smoothstep(-soft, soft, min(min(eye, brow), mouth)), inside = 1.0f - smoothstep(-soft, soft, eye);
        float2 g = float2(q.x - (q.x > 0.0f ? 0.235f : -0.235f), q.y - 0.045f);
        float glint = (1.0f - smoothstep(0.021f - soft, 0.021f + soft, length(g - float2(-0.022f, 0.050f * open - 0.035f * m.anger))))
                    + 0.7f * (1.0f - smoothstep(0.010f - soft, 0.010f + soft, length(g - float2(0.022f, -0.045f * open))));
        float2 c = float2(abs(q.x) - 0.42f, q.y + 0.105f);
        return float3(dark, glint * inside * (1.0f - m.joy) * (1.0f - m.sleep) * smoothstep(0.25f, 0.6f, open), exp(-dot(c, c) * 70.0f));
    }

    float cloud(float3 p, float s) {
        p /= s;
        p.x -= u.air.z * (p.y * 0.30f + 0.05f * sin(time() * 2.4f));
        float t = time() * 0.5f;
        float3 g = p;
        float d = length(g - float3(0.05f, 0.17f, 0.0f)) - 0.43f - 0.010f * sin(t * 1.3f);
        d = melt(d, length(g - float3(-0.41f, 0.02f, 0.05f)) - 0.32f, 0.06f);
        d = melt(d, length(g - float3(-0.76f, -0.14f, 0.0f)) - 0.225f, 0.06f);
        d = melt(d, length(g - float3(0.51f, 0.03f, 0.02f)) - 0.33f - 0.008f * sin(t), 0.06f);
        d = melt(d, length(g - float3(0.85f, -0.14f, 0.0f)) - 0.225f, 0.06f);
        d = melt(d, length(g - float3(0.24f, -0.12f, 0.31f)) - 0.29f, 0.07f);
        d = melt(d, length(g - float3(-0.22f, -0.14f, 0.27f)) - 0.27f, 0.07f);
        d = melt(d, length((g - float3(0.01f, -0.07f, 0.16f)) * float3(0.80f, 1.0f, 1.0f)) - 0.375f, 0.15f);
        d = carve(d, -g.y - 0.32f, 0.13f);
        float night = 1.0f - u.state.w;
        float3 top = mix(float3(1.0f), float3(0.56f, 0.62f, 0.80f), night * 0.75f);
        float3 base = mix(mix(u.top.xyz, float3(1.0f), 0.42f), mix(u.bottom.xyz, float3(0.30f, 0.33f, 0.45f), 0.55f), night);
        C = float4(mix(base, top, smoothstep(-0.42f, 0.30f, g.y)), 2.0f);
        return d * s;
    }

    float4 water() { return float4(1.0f, 1.0f, 1.0f, 3.0f); }

// One falling drop: its place across, how far it has fallen (0...1) and its depth.
    float3 rain(float f) {
        float h = random(f + 1.7f);
        float fallen = fract(time() * (0.62f + 0.22f * h) + h * 3.0f + f * 0.37f);
        return float3((-0.66f + f * 0.264f + 0.05f * sin(f * 5.0f)) * 0.95f, fallen, 0.26f * sin(f * 2.4f));
    }

    float4 falling(float f) {
        float3 r = rain(f);
        float y = r.y, s = smoothstep(0.0f, 0.22f, y) * (1.0f - smoothstep(0.95f, 1.0f, y)) * (0.80f + 0.35f * random(f * 3.1f)) + 0.02f;
        return float4(r.x + u.air.z * 0.55f * y * y, mix(-0.20f, lake() ? -1.42f : -1.12f, y * y), r.z, s);
    }

    float drops(float d, float3 p, float n) {
        // All drops are below the cloud. If that is further away than what has been found already, none of them counts.
        if (dry || p.y - 0.04f > d) return d;
        for (int i = 0; i < 6; i++) {
            if (float(i) >= n) break;
            float3 q = p - fall[i].xyz;
            float s = fall[i].w;
            // A ball around the drop is quicker to check than the drop.
            if (length(q) - 0.30f * s - 0.02f > d) continue;
            q.x += q.y * u.air.z * 0.5f;
            // Real drops: round below, drawn out into a fine tail above.
            float k = clamp(q.y / (0.17f * s), 0.0f, 1.0f);
            d = add(d, length(q - float3(0.0f, k * 0.17f * s, 0.0f)) - mix(0.058f, 0.002f, k * k * (3.0f - 2.0f * k)) * s, water(), 0.004f);
        }
        return d;
    }

// Distance to a sharp, flat lightning shape. Also used for its glow.
    float boltOutline(float2 p) {
        // Each strike is mirrored, moved and stretched differently, and shoots down from the cloud.
        float seed = u.mood.z, life = u.air.x, tip = mix(-0.20f, -1.30f, 1.0f - smoothstep(0.74f, 1.0f, life));
        float2 p0 = p;
        p = (p - float2((seed - 0.5f) * 0.62f, -0.14f)) / float2(seed > 0.5f ? 1.0f : -1.0f, 1.0f) / 0.98f;
        p.x += 0.022f * sin(p.y * 7.0f + seed * 40.0f);
        float2 v[7] = { float2(0.13f, 0.02f), float2(-0.21f, -0.47f), float2(-0.03f, -0.47f), float2(-0.13f, -0.96f),
                        float2(0.24f, -0.33f), float2(0.05f, -0.33f), float2(0.20f, 0.02f) };
        float d = dot(p - v[0], p - v[0]), side = 1.0f;
        for (int i = 0, j = 6; i < 7; j = i, i++) {
            float2 e = v[j] - v[i], w = p - v[i];
            float2 b = w - e * clamp(dot(w, e) / dot(e, e), 0.0f, 1.0f);
            d = min(d, dot(b, b));
            bool a = p.y >= v[i].y, c = p.y < v[j].y, g = e.x * w.y > e.y * w.x;
            if ((a && c && g) || (!a && !c && !g)) side = -side;
        }
        return max(side * sqrt(d) * 0.90f, tip - p0.y) + 0.07f * (1.0f - smoothstep(0.04f, 0.20f, life));
    }

    float bolt(float3 p) {
        float a = boltOutline(p.xy) + 0.012f, z = abs(p.z - 0.30f) - 0.035f;
        return min(max(a, z), 0.0f) + length(float2(max(a, 0.0f), max(z, 0.0f))) - 0.014f;
    }

    // A snowflake with a small round head, wrapped in a thick quilt. It breathes slowly.
    float snowflake(float3 p) {
        float breath = sin(time() * 1.25f), sway = 0.035f * sin(time() * 0.62f);
        p.xy = turn(p.xy, sway);
        float3 h = p - float3(0.0f, 0.20f, 0.0f);
        float w = 6.2832f / 6.0f, a = atan2(h.y, h.x);
        a = wrap(a, w) - w * 0.5f;
        float l = length(h.xy), e = 0.86f + kick() * 0.12f;
        float3 q = float3(cos(a) * l, abs(sin(a) * l), h.z);
        float d = capsule(q, float3(0.30f, 0.0f, 0.0f), float3(0.90f * e, 0.0f, 0.0f), 0.044f);
        d = melt(d, capsule(q, float3(0.46f, 0.0f, 0.0f), float3(0.60f, 0.20f, 0.0f), 0.036f), 0.04f);
        d = melt(d, capsule(q, float3(0.66f * e, 0.0f, 0.0f), float3(0.78f * e, 0.17f, 0.0f), 0.032f), 0.04f);
        C = float4(0.80f, 0.92f, 1.0f, 3.4f);
        d = add(d, length(h - float3(0.0f, 0.0f, 0.06f)) - 0.40f, float4(0.93f, 0.975f, 1.0f, 0.03f), 0.03f);
        // The quilt is wrapped around the body like a cloak: one side lies over the other, with a cream border.
        float3 b = p - float3(0.0f, -0.52f, 0.02f);
        b.xz = b.xz / (1.0f + 0.018f * breath);
        float round = atan2(b.x, b.z), v = b.y;
        float2 cell = float2(round * 2.2f + v * 3.6f, round * 2.2f - v * 3.6f);
        float2 puff = abs(sin(cell * 1.5708f));
        float border = b.x + 0.16f - 0.42f * b.y - 0.35f * b.y * b.y;        // the edge of the upper side
        float front = smoothstep(0.0f, 0.20f, b.z), over = mix(1.0f, smoothstep(-0.012f, 0.012f, border), front);
        float trim = front * (1.0f - smoothstep(0.075f, 0.085f, abs(border - 0.080f)));
        float quilt = ellipsoid(b, float3(0.64f, 0.50f, 0.50f));
        quilt = carve(quilt, -b.y - 0.40f, 0.16f) - 0.022f * sqrt(puff.x * puff.y) * (1.0f - trim) - 0.028f * over - 0.012f * trim;
        float seam = smoothstep(0.00f, 0.22f, min(puff.x, puff.y));
        float3 wool = mix(float3(0.86f, 0.33f, 0.32f), float3(0.97f, 0.47f, 0.41f), seam);
        d = add(d, quilt * 0.62f, float4(mix(wool, float3(1.0f, 0.94f, 0.85f), trim), 0.04f), 0.01f);
        // The collar: rolled up to the chin.
        float3 r = p - float3(0.0f, -0.115f + 0.012f * breath, 0.05f);
        r.y += 0.20f * r.z - 0.16f * r.x * r.x;
        float ring = (length(r.xz / float2(0.46f, 0.41f)) - 1.0f) * 0.43f;
        float collar = length(float2(ring, r.y * 0.88f)) - 0.130f;
        return add(d, collar * 0.8f, float4(1.0f, 0.94f, 0.85f, 0.04f), 0.006f) * 0.9f;
    }

    // Folded paper: white, with every second blade in the colour of the sky.
    float pinwheel(float3 p) {
        C = float4(1.0f, 1.0f, 1.0f, 0.35f);
        float d = capsule(p, float3(0.0f, 0.1f, -0.15f), float3(0.0f, -1.24f, -0.15f), 0.020f);
        float3 q = p - float3(0.0f, 0.12f, 0.0f);
        q.xy = turn(q.xy, -spin());
        float w = 6.2832f / 6.0f, a = atan2(q.y, q.x), id = floor(a / w);
        a = wrap(a, w) - w * 0.5f;
        float l = length(q.xy);
        float3 b = float3(cos(a) * l, sin(a) * l, q.z) - float3(0.50f, 0.04f, 0.0f);
        b.yz = turn(b.yz, 0.62f);
        b.z += b.y * b.y * 1.6f - 0.10f * b.x;
        b.y += 0.10f * b.x;
        float3 tint = mix(u.top.xyz, float3(1.0f), 0.10f + 0.25f * (1.0f - u.state.w));
        float4 c = wrap(id + 6.0f, 2.0f) < 0.5f ? float4(1.0f, 1.0f, 1.0f, 0.35f) : float4(tint, 0.35f);
        d = add(d, ellipsoid(b, float3(0.44f, 0.20f, 0.040f)), c, 0.006f);
        d = add(d, length(q - float3(0.0f, 0.0f, 0.06f)) - 0.24f, float4(1.0f, 0.79f, 0.30f, 4.0f), 0.01f);
        return d * 0.55f;
    }

// A pale sun without a face. The mist in front of it is painted in the fragment function.
    float fog(float3 p) {
        C = float4(1.0f, 0.93f, 0.78f, 4.6f);
        return length(p - float3(0.0f, 0.22f + kick() * 0.05f, 0.0f)) - 0.52f;
    }

    // A smooth ball. Craters and plains are added when it is lit, where they stay sharp.
    float moon(float3 p, float s) {
        C = float4(0.93f, 0.91f, 0.87f, -1.0f);
        return length(p) - 0.70f * s;
    }

    float drop(float3 p) {
        p.y += 0.12f;
        float k = clamp((p.y + 0.22f) / 0.98f, 0.0f, 1.0f);
        float d = length(p - float3(0.0f, -0.22f + 0.98f * k, 0.0f)) - mix(0.60f, 0.02f, k * k * (3.0f - 2.0f * k) * 0.55f + k * k * 0.45f);
        float level = mix(-0.80f, 0.72f, u.state.y) + 0.035f * sin(p.x * 5.0f + time() * 2.2f) + 0.02f * sin(p.x * 9.0f - time() * 3.0f);
        C = mix(float4(0.22f, 0.60f, 1.0f, 3.7f), float4(1.0f, 1.0f, 1.0f, 3.0f), smoothstep(-0.008f, 0.008f, p.y - level));
        return d * 0.8f;
    }

    // Pressure: one thin ring, one hand.
    float dial(float3 p) {
        C = float4(1.0f, 1.0f, 1.0f, 0.45f);
        float d = length(float2(length(p.xy) - 0.86f, p.z)) - 0.050f;
        float2 e = float2(sin(u.state.z), cos(u.state.z));
        d = add(d, length(p - float3(0.0f, 0.86f, 0.05f)) - 0.030f, float4(u.top.xyz, 0.3f), 0.004f);
        d = add(d, capsule(p, float3(0.0f, 0.0f, 0.02f), float3(e * 0.66f, 0.02f), 0.040f), float4(1.0f, 1.0f, 1.0f, 0.45f), 0.02f);
        return add(d, length(p - float3(0.0f, 0.0f, 0.02f)) - 0.30f, float4(1.0f, 0.79f, 0.30f, 4.0f), 0.01f);
    }

    // The numbers match Form in Weather.swift.
    float scene(int i, float3 p) {
        float cover = u.air.w, wet = u.air.y;
        if (i == 0) return sun(p, false);
        if (i == 1 || i == 9) {
            float3 shift = float3(u.light.xy, 0.0f);
            float d = i == 1 ? sun(p, true) : moon(p - float3(0.36f, 0.34f, -0.50f) - shift, 0.72f);
            float4 behind = C;
            float3 q = p - float3(-0.06f, -0.22f, 0.20f);
            float s = i == 1 ? mix(0.70f, 0.96f, cover) : 0.92f;
            // The cloud is certainly further away than this box around it. Then it needn't be measured.
            float3 g = q / s;
            g.x -= u.air.z * (g.y * 0.30f + 0.05f * sin(time() * 2.4f));
            if ((0.8f * length(max(abs(g - float3(0.045f, 0.08f, 0.085f)) - float3(1.03f, 0.54f, 0.52f), float3(0.0f))) - 0.14f) * s > d + 0.004f) return d;
            float e = cloud(q, s);
            float4 front = C;
            C = behind;
            return add(d, e, front, 0.004f);
        }
        if (i == 2) return cloud(p, 1.06f);
        if (i == 3 || i == 4) {
            // Before it strikes the cloud swells and trembles, then it jumps back.
            float3 c = p - float3(0.0f, 0.40f, 0.0f);
            if (i == 4) {
                float hold = u.mood.y, back = u.air.x * u.air.x;
                c.x += hold * 0.014f * sin(time() * 52.0f);
                c = c / (1.0f + hold * float3(0.07f, -0.10f, 0.05f)) - float3(0.0f, back * 0.07f, 0.0f);
            }
            float d = cloud(c, 0.96f) * 0.95f;
            if (i == 4) {
                C.xyz = C.xyz * mix(float3(0.56f, 0.58f, 0.74f), float3(1.0f), u.air.x * 0.6f);
                d = drops(d, p + float3(0.0f, 0.0f, 0.25f), 6.0f);
                return u.air.x > 0.03f ? add(d, bolt(p), float4(1.0f, 0.90f, 0.62f, 5.0f), 0.004f) : d;
            }
            return wet > 0.02f ? drops(d, p, 2.0f + 4.0f * wet) : d;
        }
        if (i == 5) return snowflake(p);
        if (i == 6) return pinwheel(p);
        if (i == 7) return fog(p);
        if (i == 8) return moon(p - float3(u.light.xy, 0.0f), 1.08f);
        if (i == 10) return drop(p);
        return dial(p);
    }

    // Distance from any point to the object, including squash, finger dents and melting between forms.
    float distance(float3 p) {
        float3 z = p - u.poke.xyz;
        float dent = u.poke.w * 0.20f * exp(-dot(z, z) * 9.0f);
        p = local(p);
        float d = scene(int(u.pose.y), p);
        if (u.frame.w < 1.0f) {
            float4 to = C;
            float a = scene(int(u.pose.x), p), s = smoothstep(0.0f, 1.0f, u.frame.w);
            // The sun keeps notes for its rays where others keep their colour. As vapour it needs a real one.
            if (s > 0.18f && C.w > 3.9f && C.w < 4.4f) C.xyz = float3(1.0f, 0.86f, 0.52f);
            if (s < 0.82f && to.w > 3.9f && to.w < 4.4f) to.xyz = float3(1.0f, 0.86f, 0.52f);
            // Between two forms everything turns to vapour, so materials never jump.
            C = float4(mix(C.xyz, to.xyz, s), s < 0.18f ? C.w : s > 0.82f ? to.w : 2.0f);
            // Halfway through, both forms are pulled into one ball.
            d = mix(mix(a, d, s), length(p) - 0.62f, 2.2f * s * (1.0f - s));
        }
        return (d + dent) / (1.0f + 0.8f * (u.fold.x + u.fold.y));
    }

    // What a shiny surface reflects: the sky, a bright horizon and two large studio lamps with crisp edges.
    float3 studio(float3 r) {
        float day = u.state.w;
        float3 c = mix(mix(u.top.xyz, u.bottom.xyz, 0.5f) * 0.80f, u.bottom.xyz, smoothstep(-0.7f, -0.05f, r.y));
        c = mix(c, u.top.xyz * 0.92f, smoothstep(0.0f, 0.75f, r.y));
        c += 0.25f * exp(-r.y * r.y * 60.0f) * mix(u.bottom.xyz, float3(1.0f), 0.5f);
        // The big lamp hangs up on the left, the thin one stands on the right.
        float across = dot(r, normalize(float3(0.86f, 0.10f, 0.50f)));
        float key = smoothstep(0.28f, 0.33f, 0.62f - abs(across + 0.36f)) * smoothstep(0.42f, 0.47f, r.y) * (1.0f - smoothstep(0.84f, 0.89f, r.y));
        float strip = smoothstep(0.93f, 0.95f, dot(r, normalize(float3(0.95f, 0.05f, 0.10f))));
        return (c + key * 1.5f + strip * 0.45f) * mix(0.62f, 1.0f, day);
    }

    // How much light reaches a point past the rest of the object.
    float shade(float3 p, float3 L) {
        float t = 0.05f, open = 1.0f;
        for (int i = 0; i < 10; i++) {
            float d = distance(p + L * t);
            open = min(open, 7.0f * d / t);
            t += clamp(d, 0.03f, 0.16f);
            if (open < 0.02f || t > 1.1f) break;
        }
        return smoothstep(0.0f, 1.0f, clamp(open, 0.0f, 1.0f));
    }

    float grain(float3 p) {
        float3 i = floor(p), f = fract(p);
        f = f * f * (3.0f - 2.0f * f);
        float a = 0.0f;
        for (int k = 0; k < 8; k++) {
            float3 o = float3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1));
            float3 w = (float3(1.0f) - o) * (float3(1.0f) - f) + o * f;
            a += w.x * w.y * w.z * hash(i + o + 40.0f);
        }
        return a;
    }
    float clouds(float3 p) { return grain(p) * 0.53f + grain(p * 2.1f + 5.2f) * 0.28f + grain(p * 4.3f + 1.7f) * 0.13f + grain(p * 8.7f) * 0.06f; }

    // A few large, soft craters. x: how deep, y: light on the far rim.
    float2 craters(float3 q) {
        float4 c[8] = { float4(-0.52f, 0.62f, 0.58f, 0.24f), float4(0.62f, 0.52f, 0.58f, 0.17f), float4(0.74f, -0.36f, 0.56f, 0.21f), float4(-0.80f, -0.10f, 0.58f, 0.13f),
                        float4(-0.40f, -0.74f, 0.54f, 0.18f), float4(0.16f, 0.88f, 0.42f, 0.12f), float4(0.26f, -0.88f, 0.38f, 0.12f), float4(-0.10f, 0.20f, -0.97f, 0.30f) };
        float2 sum = float2(0.0f);
        for (int i = 0; i < 8; i++) {
            float3 v = q - c[i].xyz;
            float l = length(v) / c[i].w;
            if (l > 1.4f) continue;
            float side = dot(v, float3(0.7f, -0.7f, 0.0f)) / c[i].w;
            sum.x += 1.0f - smoothstep(0.80f, 1.0f, l);
            sum.y += exp(-pow((l - 1.0f) * 9.0f, 2.0f)) * side;
        }
        return sum;
    }
};

struct Pixel {
    float4 position [[position]];
    // The same for the whole picture, so it is worked out only three times.
    float4 fall0 [[flat]], fall1 [[flat]], fall2 [[flat]], fall3 [[flat]], fall4 [[flat]], fall5 [[flat]];
    float4 frame [[flat]];      // the part of the picture that the object can reach: centre and half size
};

// The room a form needs, from the pictures of all its movements, with some to spare.
static float4 reach(int form, Shape s) {
    constexpr float full = 1.55f;
    float kick = max(abs(s.u.state.x), 0.0f), tilt = abs(s.u.pose.z) + abs(s.u.pose.w);
    float4 all = float4(0.0f, 0.0f, full, full);
    // Pressed, turned far or between two forms: no shortcuts.
    if (s.u.frame.w < 1.0f || s.u.fold.x + s.u.fold.y > 0.001f || tilt > 0.75f || s.lake()) return all;
    float2 light = s.u.light.xy * 1.03f;
    if (form == 0) return float4(light, float2(0.50f * (2.02f + 0.16f * s.u.mood.x + 0.60f * kick) + 0.05f));
    if (form == 2) return float4(0.0f, 0.03f, 1.30f, 0.72f + 0.2f * kick);
    if (form == 7) return float4(0.0f, 0.22f, 0.66f, 0.66f + 0.1f * kick);
    if (form == 8) return float4(light, float2(0.86f + 0.1f * kick));
    if (form == 10) return float4(0.0f, 0.0f, 0.78f + 0.1f * kick, 1.05f + 0.2f * kick);
    if (form == 11) return float4(0.0f, 0.0f, 1.04f + 0.1f * kick, 1.04f + 0.2f * kick);
    if (form == 5) return float4(0.0f, 0.02f, 1.05f + 0.1f * kick, 1.25f + 0.2f * kick);
    // The sun may be held anywhere behind the cloud. Wind bends the cloud, and carries the drops far to the side.
    float wind = abs(s.u.air.z);
    if (form == 1 || form == 9) {
        float2 low = float2(-1.17f - 0.17f * wind - 0.06f * kick, -0.82f - 0.20f * kick), high = float2(1.17f + 0.17f * wind + 0.06f * kick, 0.90f);
        float3 c = s.sunSeen(true);
        float size = s.sunSize(true) * (1.84f + 0.16f * s.u.mood.x + 0.46f * kick);
        if (form == 9) {
            c = float3(0.36f, 0.34f, -0.50f) + float3(s.u.light.xy, 0.0f);
            c.yz = s.turn(c.yz, -s.u.pose.w);
            c.xz = s.turn(c.xz, -s.u.pose.z);
            size = 0.53f;
        }
        // What is nearer looks larger, and a squeeze makes everything wider.
        float near = 5.4f / (5.4f - c.z) * (1.0f + 0.12f * kick);
        low = min(low, c.xy * near - size * near - 0.02f);
        high = max(high, c.xy * near + size * near + 0.02f);
        return float4((low + high) * 0.5f, (high - low) * 0.5f);
    }
    if ((form == 3 || form == 4) && wind < 1.05f) return float4(0.0f, -0.08f, 1.24f + 0.06f * kick + 0.45f * max(wind - 0.6f, 0.0f), 1.24f + 0.08f * kick);
    if (form == 6) return float4(0.0f, -0.08f, 1.09f + 0.08f * kick, 1.32f + 0.12f * kick);
    return all;
}

vertex Pixel objectVertex(uint id [[vertex_id]], constant Uniforms &u [[buffer(0)]]) {
    float2 p = float2(float(id % 2), float(id / 2)) * 4.0f - 1.0f;
    Pixel out;
    out.position = float4(p, 0.0f, 1.0f);
    Shape s;
    s.u = u;
    out.fall0 = s.falling(0.0f);
    out.fall1 = s.falling(1.0f);
    out.fall2 = s.falling(2.0f);
    out.fall3 = s.falling(3.0f);
    out.fall4 = s.falling(4.0f);
    out.fall5 = s.falling(5.0f);
    out.frame = reach(int(u.pose.y), s);
    return out;
}

// Sunlight on the whole screen. It is traced simply but honestly: direct light from the sun, plus one
// bounce off each edge of the screen, found by mirroring the sun behind that edge.
static float4 lightField(float2 px, float2 sun, constant Uniforms &u, float power, float3 warm, float time) {
    float2 size = u.screen.xy;
    float unit = max(size.y, size.x), scale = u.screen.w;
    float2 to = px - sun;
    float r = length(to) / unit, a = atan2(to.y, to.x);

    // Direct light, warm close to the sun and white further out, so that the sky never turns green.
    float direct = 0.62f * exp(-r * r * 34.0f) + 0.34f * exp(-r * 3.4f);
    // Long shafts that reach all the way to the edges.
    float shafts = pow(0.5f + 0.5f * cos(a * 5.0f + time * 0.05f), 5.0f) + 0.8f * pow(0.5f + 0.5f * cos(a * 8.0f - time * 0.037f + 2.0f), 7.0f)
                 + 0.6f * pow(0.5f + 0.5f * cos(a * 13.0f + time * 0.028f + 0.7f), 9.0f);
    shafts *= mix(0.22f, 1.0f, u.state.w);          // the moon only glows
    direct += shafts * 0.17f * exp(-r * 1.7f) * smoothstep(0.03f, 0.16f, r);

    // The edges of the screen as polished glass: each lights up where the light lands on it. The corners are cut by
    // whatever frame is on top, a phone or a sheet, so nothing here depends on how round they are.
    float2 ray = to / max(length(to), 1.0f);
    float force = (0.75f + 0.25f * shafts) / (0.10f + r * r * 7.0f), edge = 0.0f;
    float4 gap = float4(px.x, size.x - px.x, px.y, size.y - px.y) / scale, facing = float4(-ray.x, ray.x, -ray.y, ray.y);
    for (int i = 0; i < 4; i++) {
        float g = max(gap[i], 0.0f);
        edge += min(max(facing[i], 0.0f) * force, 2.2f) * (0.26f * exp(-g / 2.2f) + 0.24f * exp(-g / 9.0f) + 0.15f * exp(-g / 48.0f));
    }

    // One bounce: the light thrown back into the room by each edge.
    float bounce = 0.0f;
    float2 image[4] = { float2(-sun.x, sun.y), float2(2.0f * size.x - sun.x, sun.y), float2(sun.x, -sun.y), float2(sun.x, 2.0f * size.y - sun.y) };
    for (int i = 0; i < 4; i++) { float b = length(px - image[i]) / unit; bounce += 0.075f * exp(-b * b * 7.0f); }

    float glow = clamp((direct + bounce) * power, 0.0f, 1.0f), rim = clamp(edge * power, 0.0f, 1.0f);
    float3 colour = mix(warm, float3(1.0f), smoothstep(0.02f, 0.22f, r));
    float total = 1.0f - (1.0f - glow) * (1.0f - rim);
    return float4(mix(colour, mix(float3(1.0f), warm, 0.35f), rim / max(total, 0.001f) * 0.6f) * total, total);
}

// Light, shade and dusk on the whole screen, behind everything else.
static float4 roomLight(float2 px, Shape s, constant Uniforms &u) {
    float clear = s.share(0), partly = s.share(1), charge = s.share(4), flash = u.air.x;
    float4 room = float4(0.0f);
    float moonlight = s.share(8) + s.share(9) * 0.6f, sunlight = clear + partly * 0.72f, up = 1.0f - u.light.z;
    if (sunlight + moonlight + charge * flash > 0.01f && u.slot.z < 0.5f) {
        float2 at = clear + partly > 0.01f ? s.sunSeen(partly > clear).xy : u.light.xy + (s.share(9) > s.share(8) ? float2(0.33f, 0.31f) : float2(0.0f));
        if (charge > 0.5f) at = float2(0.0f, -0.6f);
        float2 lamp = u.stage.xy + at * float2(1.0f, -1.0f) * u.stage.z / 1.34f;
        float far = length(px - lamp) / max(u.screen.x, u.screen.y);
        // The side away from the sun sinks into deeper sky.
        float dark = smoothstep(0.25f, 1.05f, far) * 0.50f * sunlight * up;
        room = float4(u.top.xyz * 0.80f * dark, dark);
        // iPhone Duo: when the closing phone lets the sun set, evening falls.
        float evening = u.light.z * clamp(sunlight * 1.4f, 0.0f, 1.0f), h = px.y / u.screen.y;
        float3 dusk = h < 0.30f ? mix(float3(0.106f, 0.145f, 0.376f), float3(0.49f, 0.373f, 0.69f), h / 0.30f)
                    : h < 0.50f ? mix(float3(0.49f, 0.373f, 0.69f), float3(1.0f, 0.604f, 0.416f), (h - 0.30f) / 0.20f)
                    : h < 0.66f ? mix(float3(1.0f, 0.604f, 0.416f), float3(0.604f, 0.42f, 0.659f), (h - 0.50f) / 0.16f)
                                : mix(float3(0.604f, 0.42f, 0.659f), float3(0.165f, 0.184f, 0.431f), (h - 0.66f) / 0.34f);
        room = float4(dusk * evening, evening) + room * (1.0f - evening);
        float3 tone = sunlight > moonlight ? mix(float3(1.0f, 0.92f, 0.72f), float3(1.0f, 0.60f, 0.36f), u.light.z) : float3(0.70f, 0.79f, 1.0f);
        float4 lit = lightField(px, lamp, u, sunlight * up * up + moonlight * 0.42f + charge * flash * 0.55f, tone, u.frame.y);
        room = lit + room * (1.0f - lit.w);
    }
    return room;
}

// Only the light. It is soft, so it is drawn with few pixels and costs almost nothing.
fragment float4 lightFragment(Pixel in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    Shape s;
    s.u = u;
    s.C = float4(1.0f);
    s.dry = true;
    float4 c = roomLight(in.position.xy, s, u);
    float noise = (fract(sin(dot(in.position.xy, float2(12.9898f, 78.233f))) * 43758.5f) - 0.5f) / 255.0f;
    return float4(clamp(c.xyz + noise * c.w, 0.0f, 1.0f), c.w);
}

fragment float4 objectFragment(Pixel in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    Shape s;
    s.u = u;
    s.C = float4(1.0f);
    s.dry = false;
    s.fall[0] = in.fall0; s.fall[1] = in.fall1; s.fall[2] = in.fall2;
    s.fall[3] = in.fall3; s.fall[4] = in.fall4; s.fall[5] = in.fall5;
    float day = u.state.w, flash = u.air.x;
    float2 uv = (in.position.xy - u.stage.xy) / u.stage.z * float2(1.34f, -1.34f);

    // Below the fold lies a lake: the same picture, mirrored and seen through moving water.
    float mirror = 1.0f, water = 0.0f;
    float3 waterColour = float3(0.0f);
    if (uv.y < u.stage.w) {
        float depth = u.stage.w - uv.y, v = 1.0f / (depth * 0.55f + 0.10f), ice = u.fold.z, time = u.frame.y;
        float wave = (sin(v * 7.0f + time * 1.7f + sin(uv.x * 2.3f + time * 0.4f) * 1.6f) + 0.6f * sin(v * 12.0f - time * 2.3f + uv.x * 2.0f))
                   * (0.010f + 0.030f * abs(u.air.z)) * (0.25f + depth) * (1.0f - ice);
        float ring = 0.0f;
        for (int i = 0; i < 7; i++) {
            float f = float(i);
            if (f + 0.5f > u.air.y * 8.0f) break;
            float k = time * 0.55f + f * 0.37f, id = floor(k), age = fract(k);
            float2 c = float2(random(id + f * 7.1f) * 2.6f - 1.3f, 0.12f + random(id * 1.7f + f * 3.3f) * 1.5f);
            float l = length(float2(uv.x - c.x, (depth - c.y) * (2.2f + 1.2f / (c.y + 0.4f)))) - age * 0.7f;
            ring += sin(l * 34.0f) * exp(-abs(l) * 13.0f) * (1.0f - age);
        }
        wave += ring * 0.035f * (1.0f - ice);
        uv.y = u.stage.w + depth + wave * 1.6f;
        uv.x += wave * 0.9f;
        mirror = mix(0.62f, 0.40f, ice) * exp(-depth * 0.55f);
        water = mix(0.16f, 0.42f, ice) * (0.75f + 0.25f * smoothstep(0.0f, 0.5f, depth));
        waterColour = mix(u.top.xyz * 0.75f, float3(0.96f, 0.98f, 1.0f), ice) * mix(0.6f, 1.0f, day);
        float glint = max(0.0f, wave * 22.0f + ring * 0.35f) * (1.0f - ice);
        water += glint * 0.22f * exp(-depth * 0.8f);
        waterColour = mix(waterColour, float3(1.0f), clamp(glint, 0.0f, 1.0f) * 0.7f);
        float shore = exp(-depth * 46.0f);
        water = clamp(mix(water, 0.75f, shore * 0.55f), 0.0f, 1.0f);
        waterColour = mix(waterColour, float3(1.0f), shore * 0.6f);
    }
    float3 eye = float3(0.0f, 0.0f, 5.4f), ray = normalize(float3(uv, -5.4f));

    // Walk along the ray until it touches the object, and remember the nearest miss for smooth edges.
    float t = 3.9f, near = 1e3f, nearT = t;
    bool hit = false;
    bool close = abs(uv.x - in.frame.x) < in.frame.z && abs(uv.y - in.frame.y) < in.frame.w && in.position.x > u.slot.x && in.position.x < u.slot.y;
    for (int i = 0; i < 80 && close; i++) {
        float d = s.distance(eye + ray * t);
        if (d / t < near) { near = d / t; nearT = t; }
        if (d < 0.0008f) { hit = true; nearT = t; break; }
        t += d * 0.82f;
        if (t > 7.0f) break;
    }
    float pixel = 1.34f / u.stage.z;
    float side = max(abs(uv.x), abs(uv.y));

    // Everything painted behind the object: glow, rays and the ripples of landed rain.
    float4 back = float4(0.0f);
    float clear = s.share(0), partly = s.share(1), sunny = clear + partly * 0.75f;
    if (sunny > 0.01f) {
        float3 at = s.sunSeen(partly > clear);
        float2 q = uv - at.xy * 5.4f / (5.4f - at.z);
        float R = s.sunSize(partly > clear) * 5.4f / (5.4f - at.z), r = length(q), out = max(r - R * 0.96f, 0.0f), a = atan2(q.y, q.x), time = u.frame.y;
        float glow = 0.55f * exp(-out * 5.0f) + 0.26f * exp(-out * 2.0f);
        glow *= sunny * (u.slot.z > 0.5f ? 1.0f - smoothstep(0.80f, 1.30f, length(uv)) : u.slot.w > 0.5f ? 1.0f - smoothstep(1.05f, 1.72f, length(uv)) : 1.0f - smoothstep(1.2f, 2.2f, length(uv)));
        glow *= 1.0f - u.mood.w;
        // Peach, not lemon: yellow light over a blue sky would turn green.
        float3 air = mix(float3(1.0f, 0.84f, 0.60f), float3(1.0f, 0.97f, 0.93f), clamp(out * 2.2f, 0.0f, 1.0f));
        air = mix(air, float3(1.0f, 0.62f, 0.34f), 0.85f * u.light.z);
        back = float4(air * glow, glow * 0.94f);
    }
    float lunar = s.share(8) + s.share(9) * 0.6f;
    if (lunar > 0.01f) {
        float2 q = uv - u.light.xy - (s.share(9) > s.share(8) ? float2(0.33f, 0.31f) : float2(0.0f));
        float halo = (1.0f - u.mood.w) * 0.22f * lunar * exp(-max(length(q) - 0.62f, 0.0f) * 3.2f) * (1.0f - smoothstep(0.8f, 1.3f, length(uv)));
        back += float4(float3(0.72f, 0.80f, 1.0f) * halo, halo * 0.5f);
    }
    float charge = s.share(4);
    if (charge > 0.01f) {
        float l = max(s.boltOutline(uv), 0.0f), glow = charge * 0.95f * flash * (0.7f * exp(-l * 9.0f) + 0.3f * exp(-l * 2.6f)) * (1.0f - smoothstep(0.9f, 1.3f, length(uv)));
        back += float4(float3(0.95f, 0.88f, 1.0f) * glow, glow * 0.4f);
    }
    float wetGround = s.lake() ? 0.0f : s.share(3) * smoothstep(0.0f, 0.2f, u.air.y);
    if (wetGround > 0.01f && uv.y < -0.8f) {
        // Rings on a film of water that is only visible where drops land.
        float2 ground = float2(uv.x, (uv.y + 1.14f) * 5.2f);
        float rings = 0.0f;
        for (int i = 0; i < 6; i++) {
            float f = float(i);
            if (f >= 2.0f + 4.0f * u.air.y) break;
            float3 d = s.rain(f);
            float l = length(ground - float2(d.x + u.air.z * 0.55f, -d.z * 2.0f)), age = d.y;
            rings += exp(-pow((l - age * 0.42f) * 30.0f, 2.0f)) * (1.0f - age) * (1.0f - age);
            rings += 0.5f * exp(-pow((l - age * 0.26f) * 34.0f, 2.0f)) * (1.0f - age) * (1.0f - age);
        }
        float a = clamp(rings, 0.0f, 1.0f) * 0.75f * wetGround * (1.0f - smoothstep(0.7f, 1.1f, length(ground * float2(1.0f, 0.8f))));
        back += float4(a);
    }

    // The object itself. Vapour gets a soft edge, everything else a crisp one.
    float4 front = float4(0.0f);
    float miss = hit ? 0.0f : near * 5.4f;
    if (miss < 0.05f) {
        float3 p = eye + ray * nearT;
        s.distance(p);
        float4 m = s.C;
        bool vapour = m.w > 1.5f && m.w < 2.5f;
        s.dry = vapour;         // the drops hang below the cloud and never shade it
        // The pinwheel's distances are measured shorter than they are.
        float edge = pixel * mix(1.4f, 0.7f, s.share(6));
        float alpha = hit ? 1.0f : clamp(1.0f - miss / edge, 0.0f, 1.0f);
        if (alpha > 0.0f) {
            float2 e = float2(1.0f, -1.0f) * (vapour ? 0.004f : 0.0012f);
            float3 n = normalize(e.xyy * s.distance(p + e.xyy) + e.yyx * s.distance(p + e.yyx)
                               + e.yxy * s.distance(p + e.yxy) + e.xxx * s.distance(p + e.xxx));
            float3 V = -ray, L = normalize(float3(-0.45f, 0.85f, 0.55f)), H = normalize(L + V), R = reflect(ray, n);
            // Pixels that only touch the edge take the colour just inside it, otherwise they shine like an outline.
            float facing = clamp(dot(n, V), hit ? 0.0f : 0.45f, 1.0f), rim = pow(1.0f - facing, 4.0f), lit = dot(n, L);
            float3 key = mix(float3(0.80f, 0.85f, 1.0f), float3(1.0f, 0.98f, 0.94f), day), c;

            if (m.w > 3.9f) {
                if (m.w > 4.9f) c = mix(float3(1.0f), m.xyz, smoothstep(0.1f, 0.8f, 1.0f - facing) * (1.0f - 0.7f * flash));
                else if (m.w > 4.5f) c = mix(mix(u.bottom.xyz, m.xyz, 0.75f), float3(1.0f), 0.45f * facing) + s.studio(R) * rim * 0.4f;
                else {
                    // The sun: a warm, soft ball that glows from inside. No lamps and no gloss, so it isn't a toy.
                    float up = dot(n, normalize(float3(-0.42f, 0.62f, 0.66f))), heat = u.mood.x;
                    if (m.w > 4.1f) {
                        // A ray: cream where it is born, orange where it ends.
                        c = mix(float3(1.0f, 0.88f, 0.48f), float3(1.0f, 0.62f, 0.17f), smoothstep(0.0f, 1.0f, m.x));
                        c = mix(c, mix(float3(1.0f, 0.60f, 0.16f), float3(0.96f, 0.20f, 0.10f), m.x), heat);
                        c = mix(c * float3(0.98f, 0.86f, 0.74f), c + float3(0.03f, 0.08f, 0.12f), smoothstep(-0.4f, 0.9f, up));
                    } else {
                        c = mix(float3(1.0f, 0.52f, 0.13f), float3(1.0f, 0.70f, 0.17f), smoothstep(-0.75f, 0.15f, up));
                        c = mix(c, float3(1.0f, 0.82f, 0.30f), smoothstep(-0.05f, 0.72f, up));
                        c = mix(c, float3(1.0f, 0.93f, 0.58f), smoothstep(0.55f, 1.05f, up));
                        c = mix(c, float3(1.0f, 0.86f, 0.50f), pow(1.0f - facing, 2.6f) * 0.75f);         // light wraps around the edge
                        // Anger rises from below, like mercury.
                        c = mix(c, mix(float3(0.93f, 0.20f, 0.10f), float3(1.0f, 0.46f, 0.20f), smoothstep(-0.7f, 0.9f, up)), heat * (0.80f - 0.35f * n.y));
                    }
                    c = mix(c, c * float3(1.0f, 0.68f, 0.56f), 0.75f * u.light.z);                    // low sun
                }
            } else if (m.w > 2.9f) {
                // Water and ice: mostly clear. You see the sky through it upside down, a dark top and a bright belly.
                bool ice = m.w > 3.2f && m.w < 3.6f, filled = m.w > 3.6f;
                float3 deep = u.top.xyz * mix(0.70f, 0.72f, day), bright = mix(u.bottom.xyz, float3(1.0f), 0.55f);
                float up = n.y * 0.75f + n.x * 0.25f;
                c = mix(bright, deep, smoothstep(-0.65f, 0.75f, up));
                if (filled) c = mix(c, m.xyz, 0.62f);
                if (ice) c = mix(c, m.xyz, 0.45f) + 0.08f * max(lit, 0.0f);
                float shine = pow(max(dot(n, H), 0.0f), 90.0f) + 0.55f * smoothstep(0.80f, 0.97f, dot(n, normalize(float3(0.45f, -0.75f, 0.5f))));
                float body = ice ? 0.66f : filled ? 0.82f : 0.34f;
                float3 mirrorLight = s.studio(R) * (0.05f + 0.95f * pow(1.0f - facing, 4.0f));
                c = mix(c, float3(1.0f), clamp(shine, 0.0f, 1.0f)) + mirrorLight * (ice ? 0.30f : 0.65f);
                if (ice) c *= 0.80f + 0.30f * smoothstep(-0.4f, 0.8f, lit);
                alpha *= clamp(body + pow(1.0f - facing, 2.0f) * 0.75f + shine + dot(mirrorLight, float3(0.33f)) * 0.5f, 0.0f, 1.0f);
            } else if (vapour) {
                // The cloud: pearl. Light sinks in and comes out again, and a thin clear coat reflects the studio.
                float ao = 0.0f;
                for (int i = 1; i < 5; i++) { float h = 0.07f * float(i); ao += (h - s.distance(p + n * h)) / float(i); }
                ao = clamp(1.0f - ao * 1.35f, 0.0f, 1.0f);
                float3 to = L, warm = float3(1.0f);
                if (partly > 0.01f) {
                    // The real sun lights the cloud, from wherever the finger holds it.
                    to = normalize(L * 0.75f + normalize(s.sunAt(true) + float3(0.0f, 0.2f, 0.6f) - p) * 0.55f);
                    warm = mix(float3(1.0f), float3(1.04f, 0.99f, 0.93f), partly);
                }
                float soak = smoothstep(-0.45f, 1.10f, dot(n, to)) * mix(0.55f, 1.0f, s.shade(p + n * 0.012f, to));
                float3 under = m.xyz * mix(mix(u.top.xyz, float3(1.0f), 0.55f), float3(0.42f, 0.46f, 0.66f), 1.0f - day);
                c = mix(under * mix(0.74f, 1.0f, ao), m.xyz * mix(float3(0.80f, 0.84f, 0.98f), float3(0.94f, 0.955f, 0.98f), day) * warm * mix(0.80f, 1.0f, ao), soak);
                c += u.bottom.xyz * 0.16f * (1.0f - smoothstep(-1.0f, 0.1f, n.y)) * ao * mix(0.3f, 1.0f, day);   // light from below
                float fresnel = 0.035f + 0.965f * pow(1.0f - facing, 5.0f);
                // A broad satin sheen instead of hard lamp reflections, so it stays a cloud and not a balloon.
                float sheen = pow(max(dot(n, H), 0.0f), 14.0f) * 0.10f + pow(max(dot(n, normalize(float3(0.75f, 0.15f, 0.65f))), 0.0f), 22.0f) * 0.05f;
                c += mix(u.bottom.xyz, float3(1.0f), 0.5f) * (fresnel * 0.20f * ao * ao * ao + sheen) * mix(0.45f, 1.0f, day);
                if (partly > 0.01f) {
                    float3 behind = normalize(s.sunAt(true) - p);
                    c += float3(1.0f, 0.70f, 0.30f) * partly * 0.55f * pow(max(dot(n, behind), 0.0f), 3.0f) * pow(1.0f - facing, 1.2f);
                }
                c += flash * 0.22f * (0.4f + 0.6f * max(-n.y, 0.0f)) * float3(0.95f, 0.90f, 1.0f);   // lit from below by the lightning
            } else if (m.w < 0.0f) {
                // The moon: soft and pale, lit from the side of the current phase. The dark side stays a dim blue.
                float3 q = n;
                q.xz = s.turn(q.xz, u.pose.z * 0.6f + u.light.x * 1.2f);
                q.yz = s.turn(q.yz, u.light.y * 1.2f);
                float2 hole = s.craters(q);
                float3 sunward = normalize(u.moon.xyz + float3(-0.45f - u.light.x * 0.9f, 0.40f - u.light.y * 0.9f, 0.0f));
                float phase = smoothstep(-0.22f, 0.62f, dot(n, sunward));
                c = mix(float3(0.34f, 0.40f, 0.68f), float3(1.0f, 0.965f, 0.86f), phase);
                c *= 1.0f - 0.13f * hole.x;
                c += hole.y * mix(0.04f, 0.10f, phase) * float3(1.0f, 0.96f, 0.86f);
                c = mix(c, float3(0.72f, 0.80f, 1.0f), pow(1.0f - facing, 3.0f) * 0.45f);
            } else {
                float ao = 0.0f;
                for (int i = 1; i < 4; i++) { float h = 0.07f * float(i); ao += (h - s.distance(p + n * h)) / float(i); }
                ao = clamp(1.0f - ao * 1.8f, 0.35f, 1.0f);
                float3 shade = mix(u.top.xyz, float3(1.0f), 0.45f) * mix(0.55f, 0.92f, day);
                c = m.xyz * mix(shade, key, smoothstep(-0.5f, 0.8f, lit)) * mix(0.72f, 1.0f, ao);
                bool fabric = m.w < 0.1f;
                c *= mix(fabric ? 0.80f : 0.62f, 1.0f, s.shade(p + n * 0.01f, L));
                if (fabric) c += mix(u.bottom.xyz, float3(1.0f), 0.5f) * pow(1.0f - facing, 3.0f) * 0.22f * mix(0.4f, 1.0f, day);     // soft fuzz, no shine
                else c += s.studio(R) * (0.04f + 0.40f * pow(1.0f - facing, 5.0f)) * (0.35f + 0.65f * m.w) + max(s.studio(R) - 0.95f, 0.0f) * 0.30f * m.w;
            }
            // The face, painted onto the object so that it turns and bends with it.
            int form = u.frame.w > 0.5f ? int(u.pose.y) : int(u.pose.x);
            float shown = smoothstep(0.75f, 0.98f, s.share(form));
            bool skin = m.w > 4.1f ? m.w > 4.5f && m.w < 4.9f : form == 5 ? m.w < 0.5f && m.y > 0.95f && m.z > 0.95f : form == 6 || form == 11 ? m.w > 3.9f
                      : form == 3 || form == 4 ? vapour : form == 9 ? m.w < 0.0f : form == 1 ? m.w > 3.9f : true;
            if (shown > 0.0f && skin) {
                float3 q = s.head(form, s.local(p));
                float size = form == 1 ? 0.42f : form == 2 ? 0.70f : form < 5 ? 0.63f : form == 5 ? 0.40f : form == 6 ? 0.24f : form == 9 ? 0.50f : form == 10 ? 0.80f : form == 11 ? 0.30f : 0.52f;
                if (q.z > 0.0f) {
                    float3 look = s.face(q.xy, s.mood(form), pixel * 0.8f / size) * shown;
                    bool warm = form < 2 || form == 6 || form == 7 || form == 11;
                    c = mix(c, warm ? float3(1.0f, 0.45f, 0.24f) : float3(1.0f, 0.56f, 0.62f), look.z * (form < 2 ? 0.38f * (1.0f - u.mood.x) : form == 4 ? 0.20f : 0.42f));
                    c = mix(c, warm ? float3(0.30f, 0.12f, 0.06f) : form == 4 ? float3(0.11f, 0.08f, 0.22f) : float3(0.13f, 0.17f, 0.34f), look.x);
                    c = mix(c, float3(1.0f, 0.99f, 0.96f), clamp(look.y, 0.0f, 1.0f));
                    alpha = max(alpha, look.x * (hit ? 1.0f : 0.0f));
                }
            }
            // A trace of noise hides banding in the soft gradients.
            c += (fract(sin(dot(in.position.xy, float2(12.9898f, 78.233f))) * 43758.5f) - 0.5f) / 255.0f;
            front = float4(clamp(c, 0.0f, 1.0f) * alpha, alpha);
        }
    }

    // Mist: soft bands of light drifting in front of the pale sun. A tap parts them.
    float misty = s.share(7);
    if (misty > 0.01f) {
        for (int i = 0; i < 5; i++) {
            float f = float(i), y = 0.40f - f * 0.27f, time = u.frame.y;
            y += sign(y + 0.01f) * s.kick() * 0.30f + 0.02f * sin(time * 0.4f + f * 2.0f);
            float x = uv.x - 0.20f * sin(time * 0.16f + f * 1.7f) - (random(f + 3.0f) - 0.5f) * 0.5f;
            float curl = 0.035f * sin(x * 4.0f + time * 0.3f + f * 3.0f);
            float reach = 0.80f + 0.30f * random(f + 9.0f);
            float band = exp(-pow((uv.y - y - curl) / (0.125f + 0.05f * random(f)), 2.0f)) * (1.0f - smoothstep(reach * 0.35f, reach * 1.15f, abs(x)));
            float a = clamp(band * (0.55f + 0.16f * f), 0.0f, 0.96f) * misty;
            front = float4(mix(u.bottom.xyz, float3(1.0f), 0.75f) * a, a) + front * (1.0f - a);
        }
    }

    // Small signs of life around the characters.
    float time = u.frame.y;
    float night = (1.0f - u.mood.w) * max(s.share(8), s.share(9)) * (1.0f - smoothstep(0.1f, 0.4f, abs(s.kick())));
    if (night > 0.01f && uv.x > 0.2f && uv.y > 0.2f) {
        // Z z z
        for (int i = 0; i < 3; i++) {
            float age = fract(time * 0.16f + float(i) / 3.0f), size = 0.035f + 0.050f * age;
            float2 z = uv - u.light.xy - float2(0.56f + 0.30f * age + 0.04f * sin(age * 9.0f), 0.44f + 0.62f * age) - s.share(9) * float2(0.14f, 0.10f);
            z = s.turn(z, 0.25f * sin(age * 7.0f)) / size;
            float d = min(min(s.line2(z, float2(-1.0f, 1.0f), float2(1.0f, 1.0f), 0.24f), s.line2(z, float2(1.0f, 1.0f), float2(-1.0f, -1.0f), 0.24f)), s.line2(z, float2(-1.0f, -1.0f), float2(1.0f, -1.0f), 0.24f)) * size;
            float a = (1.0f - smoothstep(-pixel, pixel, d)) * night * 0.85f * smoothstep(0.0f, 0.15f, age) * (1.0f - smoothstep(0.65f, 1.0f, age));
            front = float4(float3(0.86f, 0.90f, 1.0f) * a, a) + front * (1.0f - a);
        }
    }
    float steam = clear * smoothstep(0.45f, 0.9f, u.mood.x);
    if (steam > 0.01f && uv.y > -0.2f) {
        // An angry sun lets off steam on both sides, in time with its fits.
        for (int i = 0; i < 6; i++) {
            float f = float(i), way = i < 3 ? -1.0f : 1.0f, age = fract(time * 0.62f + fract(f * 0.333f) + (i < 3 ? 0.0f : 0.17f));
            float2 at = u.light.xy + float2(way * (0.50f + 0.42f * sqrt(age)), 0.40f + 0.52f * age);
            float d = length(uv - at) - (0.055f + 0.110f * age);
            float a = (1.0f - smoothstep(-0.075f, 0.02f, d)) * steam * 0.80f * smoothstep(0.0f, 0.12f, age) * (1.0f - smoothstep(0.35f, 1.0f, age));
            front = float4(float3(a), a) + front * (1.0f - a);
        }
    }
    float cold = s.share(5);
    if (cold > 0.01f) {
        // Breath in the cold air.
        float age = fract(time * 1.25f / 6.2832f + 0.35f);
        float2 at = float2(0.16f + 0.34f * age, 0.10f + 0.16f * age), d = (uv - at) / float2(1.5f, 1.0f);
        float a = exp(-dot(d, d) / (0.0016f + 0.010f * age)) * cold * 0.60f * smoothstep(0.0f, 0.2f, age) * (1.0f - smoothstep(0.4f, 0.9f, age));
        front = float4(float3(a), a) + front * (1.0f - a);
    }

    float2 g = float2(uv.x * 1.2f, (uv.y + 1.19f) * 13.0f);
    float grounded = clamp(1.0f - s.share(0) - s.share(7) - s.share(8) - s.share(3), 0.0f, 1.0f);
    float shadow = s.lake() || side > 1.34f ? 0.0f : exp(-dot(g, g) * 1.6f) * 0.10f * grounded;
    float4 colour = front + (back + float4(u.top.xyz * 0.12f * shadow, shadow)) * (1.0f - front.w);
    float4 room = u.slot.w > 0.5f ? float4(0.0f) : roomLight(in.position.xy, s, u);
    colour += room * (1.0f - clamp(colour.w, 0.0f, 1.0f));
    if (water > 0.0f) { colour *= mix(1.0f, mirror, clamp(front.w + back.w, 0.0f, 1.0f)); colour += float4(waterColour * water, water) * (1.0f - min(colour.w, 1.0f)); }
    return colour;
}
