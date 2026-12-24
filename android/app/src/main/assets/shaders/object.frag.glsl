#version 300 es
precision highp float;
precision highp int;
// Made by port.py from Object.metal of the iPhone app. Change it there and not here.
//  U: frame, state, air, pose, top, bottom, moon, poke, stage, fold, light, screen, slot, mood
uniform vec4 U[14];
flat in vec4 fall0, fall1, fall2, fall3, fall4, fall5, frame;
out vec4 result;
vec2 place() { return vec2(gl_FragCoord.x, U[11].y - gl_FragCoord.y); }     // counted from the top, like on the iPhone
float random(float x) { return fract(sin(x * 91.7) * 43758.5); }

float hash(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}

// What a face shows. Every value runs from 0 to 1 and they can be mixed.
struct Mood { float open, joy, anger, sad, sleep, wow, even; };

const float CHANCE_A[6] = float[6](0.484375, 0.050781, 0.855957, 0.611328, 0.425781, 0.242188);
const float CHANCE_B[6] = float[6](0.605469, 0.762695, 0.703125, 0.613281, 0.332031, 0.964844);
const float CHANCE_C[6] = float[6](0.000000, 0.119141, 0.210938, 0.484375, 0.050781, 0.855957);
const float CHANCE_D[6] = float[6](0.933594, 0.849609, 0.233307, 0.296875, 0.441406, 0.015625);
const float CHANCE_E[6] = float[6](0.000000, 0.867188, 0.519775, 0.230469, 0.020020, 0.113281);
vec4 fall[6];
bool dry;
vec4 C;

float time() { return U[0].y; }
float spin() { return U[0].z; }
float kick() { return U[1].x; }
bool lake() { return U[8].w > -9.0; }
vec2 turn(vec2 v, float a);
float wrap(float x, float y);
float melt(float a, float b, float k);
float carve(float a, float b, float k);
float capsule(vec3 p, vec3 a, vec3 b, float r);
float ellipsoid(vec3 p, vec3 r);
float add(float d, float e, vec4 colour, float k);
float share(int form);
vec3 sunAt(bool behindCloud);
vec3 sunSeen(bool behindCloud);
float sunSize(bool behindCloud);
float sun(vec3 p, bool behindCloud);
vec3 local(vec3 p);
float now_and_then(float every, float hold, float shift);
Mood mood(int form);
vec3 head(int form, vec3 p);
float line2(vec2 p, vec2 a, vec2 b, float r);
float bow(vec2 p, float radius, float reach, float r);
vec3 face(vec2 q, Mood m, float soft);
float cloud(vec3 p, float s);
vec4 wetness();
vec3 rain(float f);
vec4 falling(float f);
float drops(float d, vec3 p, float n);
float boltOutline(vec2 p);
float bolt(vec3 p);
float snowflake(vec3 p);
float pinwheel(vec3 p);
float fog(vec3 p);
float moon(vec3 p, float s);
float drop(vec3 p);
float dial(vec3 p);
float scene(int i, vec3 p);
float reachOf(vec3 p);
vec3 studio(vec3 r);
float shadeAt(vec3 p, vec3 L);
float grain(vec3 p);
float clouds(vec3 p);
vec2 craters(vec3 q);

// Building blocks
vec2 turn(vec2 v, float a) { float c = cos(a), s = sin(a); return vec2(v.x * c - v.y * s, v.x * s + v.y * c); }
float wrap(float x, float y) { return x - y * floor(x / y); }
float melt(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }
float carve(float a, float b, float k) { return -melt(-a, -b, k); }
float capsule(vec3 p, vec3 a, vec3 b, float r) {
    vec3 q = p - a, l = b - a;
    return length(q - l * clamp(dot(q, l) / dot(l, l), 0.0, 1.0)) - r;
}
float ellipsoid(vec3 p, vec3 r) { float k = length(p / r), m = length(p / (r * r)); return k * (k - 1.0) / max(m, 1e-4); }

// Joins another part, blending both its surface and its colour. Returns the new distance.
float add(float d, float e, vec4 colour, float k) {
    C = mix(C, colour, clamp(0.5 + 0.5 * (d - e) / k, 0.0, 1.0));
    return melt(d, e, k);
}

// Weather forms
// How much of a form is on screen right now, while two of them melt.
float share(int form) {
    float m = smoothstep(0.0, 1.0, U[0].w);
    return (int(U[3].y) == form ? m : 0.0) + (int(U[3].x) == form ? 1.0 - m : 0.0);
}

// Centre and radius of the sun or moon in the scene.
vec3 sunAt(bool behindCloud) {
    vec3 c = behindCloud ? vec3(mix(0.20, 0.44, U[2].w), mix(0.24, 0.42, U[2].w), -0.50) : vec3(0.0);
    // Too hot: it trembles with anger, in short fits.
    float fit = U[13].x * smoothstep(0.55, 0.75, sin(time() * 1.3)) * 0.012;
    return c + vec3(U[10].x + fit * sin(time() * 47.0), U[10].y, 0.0);
}
// The same place after the whole scene has been turned, where the eye sees it.
vec3 sunSeen(bool behindCloud) {
    vec3 c = sunAt(behindCloud);
    c.yz = turn(c.yz, -U[3].w);
    c.xz = turn(c.xz, -U[3].z);
    return c;
}
float sunSize(bool behindCloud) { return (behindCloud ? mix(0.52, 0.40, U[2].w) : 0.50) * (1.0 + kick() * 0.10); }

// The sun: a ball, and a ring of rays that float around it. A wave runs through them all the time,
// a tap throws them outwards, and heat makes them long and sharp.
float sun(vec3 p, bool behindCloud) {
    float R = sunSize(behindCloud), heat = U[13].x;
    vec3 q = (p - sunAt(behindCloud)) / R;
    C = vec4(0.0, 0.0, 0.0, 4.0);
    float d = length(q) - 1.0;
    float w = 6.2832 / 14.0, a = atan(q.y, q.x) + time() * 0.07, id = floor(a / w);
    a = wrap(a, w) - w * 0.5;
    float l = length(q.xy), odd = wrap(id + 14.0, 2.0);
    float wave = 0.5 + 0.5 * sin(time() * (2.1 + 2.5 * heat) - id * w * 2.0);
    float start = 1.24 + 0.05 * wave + 0.22 * max(kick(), 0.0);
    float size = mix(0.26, 0.09, odd) + 0.12 * wave + 0.16 * heat + 0.22 * max(kick(), 0.0);
    vec2 g = vec2(cos(a) * l - start, sin(a) * l);
    float k = clamp(g.x / size, 0.0, 1.0);
    float ray = length(vec3(g.x - k * size, g.y, q.z)) - mix(mix(0.135, 0.095, odd), mix(0.075, 0.012, heat), k);
    if (ray < d) { d = ray; C = vec4(k, 0.0, 0.0, 4.2); }
    return d * R * 0.88;
}

// The same turning and squeezing as in `distance`, to find a place on the object itself.
vec3 local(vec3 p) {
    // iPhone Duo: the closing hinge presses the object together, and it bulges the other way.
    p.x *= (1.0 + U[9].x * 0.95) / (1.0 + U[9].y * 0.25);
    p.y *= (1.0 + U[9].y * 0.75) / (1.0 + U[9].x * 0.28);
    float q = 1.0 + kick() * 0.10;
    p.y *= q;
    p.xz = p.xz / sqrt(q);
    p.xz = turn(p.xz, U[3].z);
    p.yz = turn(p.yz, U[3].w);
    return p;
}

// 1 for `hold` seconds away of every `every`, with soft ends.
float now_and_then(float every, float hold, float shift) {
    float t = wrap(time() + shift, every);
    return smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(hold - 0.5, hold, t));
}

Mood mood(int form) {
    float t = time(), touched = smoothstep(0.10, 0.40, abs(kick())), wet = U[2].y, flash = U[2].x;
    float beat = wrap(t, 4.7), again = wrap(t + 2.1, 11.3);
    float blink = max(exp(-pow((beat - 4.3) * 13.0, 2.0)), exp(-pow((again - 3.0) * 13.0, 2.0)));
    Mood m = Mood( 1.0 - blink, touched, 0.0, 0.0, 0.0, 0.0, 0.0 );
    if (form < 2) {                                             // sun: happy, or furious when it is too hot
        m.anger = U[13].x;
        m.joy = touched * (1.0 - U[13].x);
        m.wow = touched * U[13].x;
        m.open *= 1.0 - 0.72 * smoothstep(0.05, 0.75, U[10].z);
    } else if (form == 2) {                                     // cloud: neither glad nor sad, dozes off now and then
        m.even = 1.0;
        m.joy = 0.0;
        m.wow = touched;
        m.sleep = now_and_then(13.0, 4.5, 6.0) * (1.0 - touched);
        m.open *= 0.88;
    } else if (form == 3) {                                     // rain: a little sad, screwed up when it pours
        m.sad = smoothstep(0.34, 0.40, wet) * (1.0 - touched);
        m.open *= 1.0 - 0.55 * smoothstep(0.65, 0.95, wet);
    } else if (form == 4) {                                     // storm: holds its breath, then shouts
        m.anger = 1.0;
        m.joy = 0.0;
        m.open *= 1.0 - 0.90 * U[13].y;
        m.wow = smoothstep(0.15, 0.45, flash);
    } else if (form == 5) {                                     // snow: warm and sleepy
        float awake = now_and_then(9.0, 3.4, 0.0);
        m.sleep = (1.0 - awake) * (1.0 - touched);
        m.open *= 0.62;
    } else if (form == 6) {                                     // wind: can hardly believe it
        m.wow = smoothstep(0.50, 0.85, abs(U[2].z));
        m.joy = max(touched, smoothstep(0.10, 0.25, abs(U[2].z)) * now_and_then(7.0, 3.0, 0.0)) * (1.0 - m.wow);
    } else if (form == 7) {                                     // fog: yawns
        m.wow = now_and_then(9.0, 2.2, 4.0) * (1.0 - touched);
        m.sleep = m.wow;
        m.open *= 0.55;
    } else if (form < 10) {                                     // moon: asleep, until someone wakes it
        m.sleep = 1.0 - touched;
        m.wow = touched;
        m.joy = 0.0;
    } else if (form == 10) {                                    // humidity: thirsty when the air is dry
        m.sad = (1.0 - smoothstep(0.22, 0.42, U[1].y)) * (1.0 - touched);
        m.joy = max(touched, smoothstep(0.72, 0.88, U[1].y) * now_and_then(6.0, 3.0, 0.0));
    } else {                                                    // pressure: the glass falls, and so does its face
        m.sad = (1.0 - smoothstep(-0.9, -0.3, U[1].z)) * (1.0 - touched);
        m.joy = max(touched, smoothstep(0.5, 1.1, U[1].z) * now_and_then(6.0, 3.0, 0.0));
    }
    return m;
}

// Where a point on the object lies on its face. z is above 0 on the side with the face.
vec3 head(int form, vec3 p) {
    float t = time(), idle = sin(t * 0.37) * sin(t * 0.23 + 1.0);
    vec2 look = vec2(idle * 0.30, 0.05 * sin(t * 0.5));
    if (form == 2 || form == 3 || form == 4) {
        float size = form == 2 ? 1.06 : 0.96;
        p = (p - vec3(0.0, form == 2 ? 0.0 : 0.40, 0.0)) / size;
        p.x -= U[2].z * (p.y * 0.30 + 0.05 * sin(t * 2.4));
        return vec3((p.xy - vec2(0.01 + look.x * 0.16, -0.085 + look.y)) / 0.66, p.z);
    }
    if (form == 10) return vec3((p.xy - vec2(look.x * 0.16, -0.30 + look.y)) / 0.80, p.z);
    vec3 c = vec3(0.0), sun = vec3(U[10].xy, 0.0);
    float r = 1.0;
    if (form < 2) {
        c = sunAt(form == 1); r = sunSize(form == 1);
        look += clamp(U[10].xy * 1.25, -0.6, 0.6) + vec2(0.0, form == 1 ? 0.30 : 0.0);
    }
    if (form == 5) { c = vec3(0.0, 0.20, 0.06); r = 0.40; look *= 0.5; }
    if (form == 6) { c = vec3(0.0, 0.12, 0.06); r = 0.24; }
    if (form == 7) { c = vec3(0.0, 0.22 + kick() * 0.05, 0.0); r = 0.52; }
    if (form == 8) { c = sun; r = 0.756; look = vec2(0.10, -0.10 + 0.03 * sin(t * 0.9)) + U[10].xy * 1.2; }
    if (form == 9) { c = vec3(0.36, 0.34, -0.50) + sun; r = 0.504; look = vec2(0.0, 0.28) + U[10].xy * 1.2; }
    if (form == 11) { c = vec3(0.0, 0.0, 0.02); r = 0.30; }
    p = (p - c) / r;
    p.xz = turn(p.xz, look.x);
    p.yz = turn(p.yz, look.y);
    return p;
}

float line2(vec2 p, vec2 a, vec2 b, float r) {
    vec2 q = p - a, l = b - a;
    return length(q - l * clamp(dot(q, l) / dot(l, l), 0.0, 1.0)) - r;
}

// A line bent into part of a circle, with round ends. It opens downwards and reaches `reach` radians to each side.
float bow(vec2 p, float radius, float reach, float r) {
    p.x = abs(p.x);
    vec2 end = vec2(sin(reach), cos(reach));
    return (end.y * p.x > end.x * p.y ? length(p - end * radius) : abs(length(p) - radius)) - r;
}

// One face for the whole cast. Returns how much is eye, mouth or brow, the light in the eyes, and the blush.
vec3 face(vec2 q, Mood m, float soft) {
    vec2 e = vec2(abs(q.x) - 0.235, q.y - 0.045);
    float open = max(0.07, m.open);
    vec2 r = vec2(0.072 + 0.010 * m.wow, 0.125 * open * (1.0 + 0.12 * m.wow));
    float k = length(e / r), eye = (k - 1.0) * k / max(length(e / (r * r)), 0.001);
    // Lids: slanting inwards when angry, outwards when sad.
    eye = mix(eye, max(eye, (e.y - 0.030 - e.x * 0.62) * 0.85), m.anger);
    eye = mix(eye, max(eye, (e.y - 0.060 + e.x * 0.50) * 0.89), m.sad);
    // Delighted eyes are arches, sleeping eyes are the same arches upside down.
    float arch = bow(e + vec2(0.0, 0.045), 0.085, 1.15, 0.019);
    float shut = bow(vec2(e.x, 0.045 - e.y), 0.085, 1.10, 0.017);
    eye = mix(mix(eye, shut, m.sleep), arch, m.joy);
    float brow = line2(e, vec2(-0.095, 0.105), vec2(0.085, 0.205), 0.022) + (1.0 - m.anger) * 0.08;
    brow = min(brow, line2(e, vec2(-0.070, 0.225), vec2(0.075, 0.175), 0.014) + (1.0 - m.sad) * 0.08);
    // Mouth: a smile, a laugh, a frown, a straight line or an O.
    vec2 a = vec2(q.x, q.y + 0.085), b = vec2(q.x, q.y + 0.235);
    float mouth = bow(vec2(a.x, -a.y), 0.105, 0.92, 0.0145);
    mouth = mix(mouth, max(length(a + vec2(0.0, 0.045)) - 0.105, a.y + 0.045), m.joy);
    mouth = mix(mouth, bow(b, 0.100, 0.95, 0.0145), max(m.sad, m.anger));
    mouth = mix(mouth, line2(q, vec2(-0.062, -0.172), vec2(0.062, -0.172), 0.0145), m.even);
    vec2 o = vec2(q.x, q.y + 0.165) / vec2(0.058, 0.072);
    mouth = mix(mouth, (length(o) - 1.0) * 0.06, m.wow);
    float dark = 1.0 - smoothstep(-soft, soft, min(min(eye, brow), mouth)), inside = 1.0 - smoothstep(-soft, soft, eye);
    vec2 g = vec2(q.x - (q.x > 0.0 ? 0.235 : -0.235), q.y - 0.045);
    float glint = (1.0 - smoothstep(0.021 - soft, 0.021 + soft, length(g - vec2(-0.022, 0.050 * open - 0.035 * m.anger))))
                + 0.7 * (1.0 - smoothstep(0.010 - soft, 0.010 + soft, length(g - vec2(0.022, -0.045 * open))));
    vec2 c = vec2(abs(q.x) - 0.42, q.y + 0.105);
    return vec3(dark, glint * inside * (1.0 - m.joy) * (1.0 - m.sleep) * smoothstep(0.25, 0.6, open), exp(-dot(c, c) * 70.0));
}

float cloud(vec3 p, float s) {
    p /= s;
    p.x -= U[2].z * (p.y * 0.30 + 0.05 * sin(time() * 2.4));
    float t = time() * 0.5;
    vec3 g = p;
    float d = length(g - vec3(0.05, 0.17, 0.0)) - 0.43 - 0.010 * sin(t * 1.3);
    d = melt(d, length(g - vec3(-0.41, 0.02, 0.05)) - 0.32, 0.06);
    d = melt(d, length(g - vec3(-0.76, -0.14, 0.0)) - 0.225, 0.06);
    d = melt(d, length(g - vec3(0.51, 0.03, 0.02)) - 0.33 - 0.008 * sin(t), 0.06);
    d = melt(d, length(g - vec3(0.85, -0.14, 0.0)) - 0.225, 0.06);
    d = melt(d, length(g - vec3(0.24, -0.12, 0.31)) - 0.29, 0.07);
    d = melt(d, length(g - vec3(-0.22, -0.14, 0.27)) - 0.27, 0.07);
    d = melt(d, length((g - vec3(0.01, -0.07, 0.16)) * vec3(0.80, 1.0, 1.0)) - 0.375, 0.15);
    d = carve(d, -g.y - 0.32, 0.13);
    float night = 1.0 - U[1].w;
    vec3 top = mix(vec3(1.0), vec3(0.56, 0.62, 0.80), night * 0.75);
    vec3 base = mix(mix(U[4].xyz, vec3(1.0), 0.42), mix(U[5].xyz, vec3(0.30, 0.33, 0.45), 0.55), night);
    C = vec4(mix(base, top, smoothstep(-0.42, 0.30, g.y)), 2.0);
    return d * s;
}

vec4 wetness() { return vec4(1.0, 1.0, 1.0, 3.0); }

// One falling drop: its place across, how far it has fallen (0...1) and its depth.
vec3 rain(float f) {
    float h = CHANCE_D[int(f + 0.5)];
    float fallen = fract(time() * (0.62 + 0.22 * h) + h * 3.0 + f * 0.37);
    return vec3((-0.66 + f * 0.264 + 0.05 * sin(f * 5.0)) * 0.95, fallen, 0.26 * sin(f * 2.4));
}

vec4 falling(float f) {
    vec3 r = rain(f);
    float y = r.y, s = smoothstep(0.0, 0.22, y) * (1.0 - smoothstep(0.95, 1.0, y)) * (0.80 + 0.35 * CHANCE_E[int(f + 0.5)]) + 0.02;
    return vec4(r.x + U[2].z * 0.55 * y * y, mix(-0.20, lake() ? -1.42 : -1.12, y * y), r.z, s);
}

float drops(float d, vec3 p, float n) {
    // All drops are below the cloud. If that is further away than what has been found already, none of them counts.
    if (dry || p.y - 0.04 > d) return d;
    for (int i = 0; i < 6; i++) {
        if (float(i) >= n) break;
        vec3 q = p - fall[i].xyz;
        float s = fall[i].w;
        // A ball around the drop is quicker to check than the drop.
        if (length(q) - 0.30 * s - 0.02 > d) continue;
        q.x += q.y * U[2].z * 0.5;
        // Real drops: round below, drawn away into a fine tail above.
        float k = clamp(q.y / (0.17 * s), 0.0, 1.0);
        d = add(d, length(q - vec3(0.0, k * 0.17 * s, 0.0)) - mix(0.058, 0.002, k * k * (3.0 - 2.0 * k)) * s, wetness(), 0.004);
    }
    return d;
}

// Distance to a sharp, flat lightning shape. Also used for its glow.
float boltOutline(vec2 p) {
    // Each strike is mirrored, moved and stretched differently, and shoots down from the cloud.
    float seed = U[13].z, life = U[2].x, tip = mix(-0.20, -1.30, 1.0 - smoothstep(0.74, 1.0, life));
    vec2 p0 = p;
    p = (p - vec2((seed - 0.5) * 0.62, -0.14)) / vec2(seed > 0.5 ? 1.0 : -1.0, 1.0) / 0.98;
    p.x += 0.022 * sin(p.y * 7.0 + seed * 40.0);
    vec2 v[7] = vec2[7]( vec2(0.13, 0.02), vec2(-0.21, -0.47), vec2(-0.03, -0.47), vec2(-0.13, -0.96),
                    vec2(0.24, -0.33), vec2(0.05, -0.33), vec2(0.20, 0.02) );
    float d = dot(p - v[0], p - v[0]), side = 1.0;
    for (int i = 0, j = 6; i < 7; j = i, i++) {
        vec2 e = v[j] - v[i], w = p - v[i];
        vec2 b = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
        d = min(d, dot(b, b));
        bool a = p.y >= v[i].y, c = p.y < v[j].y, g = e.x * w.y > e.y * w.x;
        if ((a && c && g) || (!a && !c && !g)) side = -side;
    }
    return max(side * sqrt(d) * 0.90, tip - p0.y) + 0.07 * (1.0 - smoothstep(0.04, 0.20, life));
}

float bolt(vec3 p) {
    float a = boltOutline(p.xy) + 0.012, z = abs(p.z - 0.30) - 0.035;
    return min(max(a, z), 0.0) + length(vec2(max(a, 0.0), max(z, 0.0))) - 0.014;
}

// A snowflake with a small round head, wrapped in a thick quilt. It breathes slowly.
float snowflake(vec3 p) {
    float breath = sin(time() * 1.25), sway = 0.035 * sin(time() * 0.62);
    p.xy = turn(p.xy, sway);
    vec3 h = p - vec3(0.0, 0.20, 0.0);
    float w = 6.2832 / 6.0, a = atan(h.y, h.x);
    a = wrap(a, w) - w * 0.5;
    float l = length(h.xy), e = 0.86 + kick() * 0.12;
    vec3 q = vec3(cos(a) * l, abs(sin(a) * l), h.z);
    float d = capsule(q, vec3(0.30, 0.0, 0.0), vec3(0.90 * e, 0.0, 0.0), 0.044);
    d = melt(d, capsule(q, vec3(0.46, 0.0, 0.0), vec3(0.60, 0.20, 0.0), 0.036), 0.04);
    d = melt(d, capsule(q, vec3(0.66 * e, 0.0, 0.0), vec3(0.78 * e, 0.17, 0.0), 0.032), 0.04);
    C = vec4(0.80, 0.92, 1.0, 3.4);
    d = add(d, length(h - vec3(0.0, 0.0, 0.06)) - 0.40, vec4(0.93, 0.975, 1.0, 0.03), 0.03);
    // The quilt is wrapped around the body like a cloak: one side lies over the other, with a cream border.
    vec3 b = p - vec3(0.0, -0.52, 0.02);
    b.xz = b.xz / (1.0 + 0.018 * breath);
    float round = atan(b.x, b.z), v = b.y;
    vec2 cell = vec2(round * 2.2 + v * 3.6, round * 2.2 - v * 3.6);
    vec2 puff = abs(sin(cell * 1.5708));
    float border = b.x + 0.16 - 0.42 * b.y - 0.35 * b.y * b.y;        // the edge of the upper side
    float front = smoothstep(0.0, 0.20, b.z), over = mix(1.0, smoothstep(-0.012, 0.012, border), front);
    float trim = front * (1.0 - smoothstep(0.075, 0.085, abs(border - 0.080)));
    float quilt = ellipsoid(b, vec3(0.64, 0.50, 0.50));
    quilt = carve(quilt, -b.y - 0.40, 0.16) - 0.022 * sqrt(puff.x * puff.y) * (1.0 - trim) - 0.028 * over - 0.012 * trim;
    float seam = smoothstep(0.00, 0.22, min(puff.x, puff.y));
    vec3 wool = mix(vec3(0.86, 0.33, 0.32), vec3(0.97, 0.47, 0.41), seam);
    d = add(d, quilt * 0.62, vec4(mix(wool, vec3(1.0, 0.94, 0.85), trim), 0.04), 0.01);
    // The collar: rolled up to the chin.
    vec3 r = p - vec3(0.0, -0.115 + 0.012 * breath, 0.05);
    r.y += 0.20 * r.z - 0.16 * r.x * r.x;
    float ring = (length(r.xz / vec2(0.46, 0.41)) - 1.0) * 0.43;
    float collar = length(vec2(ring, r.y * 0.88)) - 0.130;
    return add(d, collar * 0.8, vec4(1.0, 0.94, 0.85, 0.04), 0.006) * 0.9;
}

// Folded paper: white, with every second blade in the colour of the sky.
float pinwheel(vec3 p) {
    C = vec4(1.0, 1.0, 1.0, 0.35);
    float d = capsule(p, vec3(0.0, 0.1, -0.15), vec3(0.0, -1.24, -0.15), 0.020);
    vec3 q = p - vec3(0.0, 0.12, 0.0);
    q.xy = turn(q.xy, -spin());
    float w = 6.2832 / 6.0, a = atan(q.y, q.x), id = floor(a / w);
    a = wrap(a, w) - w * 0.5;
    float l = length(q.xy);
    vec3 b = vec3(cos(a) * l, sin(a) * l, q.z) - vec3(0.50, 0.04, 0.0);
    b.yz = turn(b.yz, 0.62);
    b.z += b.y * b.y * 1.6 - 0.10 * b.x;
    b.y += 0.10 * b.x;
    vec3 tint = mix(U[4].xyz, vec3(1.0), 0.10 + 0.25 * (1.0 - U[1].w));
    vec4 c = wrap(id + 6.0, 2.0) < 0.5 ? vec4(1.0, 1.0, 1.0, 0.35) : vec4(tint, 0.35);
    d = add(d, ellipsoid(b, vec3(0.44, 0.20, 0.040)), c, 0.006);
    d = add(d, length(q - vec3(0.0, 0.0, 0.06)) - 0.24, vec4(1.0, 0.79, 0.30, 4.0), 0.01);
    return d * 0.55;
}

// A pale sun without a face. The mist in front of it is painted in the fragment function.
float fog(vec3 p) {
    C = vec4(1.0, 0.93, 0.78, 4.6);
    return length(p - vec3(0.0, 0.22 + kick() * 0.05, 0.0)) - 0.52;
}

// A smooth ball. Craters and plains are added when it is lit, where they stay sharp.
float moon(vec3 p, float s) {
    C = vec4(0.93, 0.91, 0.87, -1.0);
    return length(p) - 0.70 * s;
}

float drop(vec3 p) {
    p.y += 0.12;
    float k = clamp((p.y + 0.22) / 0.98, 0.0, 1.0);
    float d = length(p - vec3(0.0, -0.22 + 0.98 * k, 0.0)) - mix(0.60, 0.02, k * k * (3.0 - 2.0 * k) * 0.55 + k * k * 0.45);
    float level = mix(-0.80, 0.72, U[1].y) + 0.035 * sin(p.x * 5.0 + time() * 2.2) + 0.02 * sin(p.x * 9.0 - time() * 3.0);
    C = mix(vec4(0.22, 0.60, 1.0, 3.7), vec4(1.0, 1.0, 1.0, 3.0), smoothstep(-0.008, 0.008, p.y - level));
    return d * 0.8;
}

// Pressure: one thin ring, one hand.
float dial(vec3 p) {
    C = vec4(1.0, 1.0, 1.0, 0.45);
    float d = length(vec2(length(p.xy) - 0.86, p.z)) - 0.050;
    vec2 e = vec2(sin(U[1].z), cos(U[1].z));
    d = add(d, length(p - vec3(0.0, 0.86, 0.05)) - 0.030, vec4(U[4].xyz, 0.3), 0.004);
    d = add(d, capsule(p, vec3(0.0, 0.0, 0.02), vec3(e * 0.66, 0.02), 0.040), vec4(1.0, 1.0, 1.0, 0.45), 0.02);
    return add(d, length(p - vec3(0.0, 0.0, 0.02)) - 0.30, vec4(1.0, 0.79, 0.30, 4.0), 0.01);
}

// The numbers match Form in Weather.swift.
float scene(int i, vec3 p) {
    float cover = U[2].w, wet = U[2].y;
    if (i == 0) return sun(p, false);
    if (i == 1 || i == 9) {
        vec3 shift = vec3(U[10].xy, 0.0);
        float d = i == 1 ? sun(p, true) : moon(p - vec3(0.36, 0.34, -0.50) - shift, 0.72);
        vec4 behind = C;
        vec3 q = p - vec3(-0.06, -0.22, 0.20);
        float s = i == 1 ? mix(0.70, 0.96, cover) : 0.92;
        // The cloud is certainly further away than this box around it. Then it needn't be measured.
        vec3 g = q / s;
        g.x -= U[2].z * (g.y * 0.30 + 0.05 * sin(time() * 2.4));
        if ((0.8 * length(max(abs(g - vec3(0.045, 0.08, 0.085)) - vec3(1.03, 0.54, 0.52), 0.0)) - 0.14) * s > d + 0.004) return d;
        float e = cloud(q, s);
        vec4 front = C;
        C = behind;
        return add(d, e, front, 0.004);
    }
    if (i == 2) return cloud(p, 1.06);
    if (i == 3 || i == 4) {
        // Before it strikes the cloud swells and trembles, then it jumps back.
        vec3 c = p - vec3(0.0, 0.40, 0.0);
        if (i == 4) {
            float hold = U[13].y, back = U[2].x * U[2].x;
            c.x += hold * 0.014 * sin(time() * 52.0);
            c = c / (1.0 + hold * vec3(0.07, -0.10, 0.05)) - vec3(0.0, back * 0.07, 0.0);
        }
        float d = cloud(c, 0.96) * 0.95;
        if (i == 4) {
            C.xyz = C.xyz * mix(vec3(0.56, 0.58, 0.74), vec3(1.0), U[2].x * 0.6);
            d = drops(d, p + vec3(0.0, 0.0, 0.25), 6.0);
            return U[2].x > 0.03 ? add(d, bolt(p), vec4(1.0, 0.90, 0.62, 5.0), 0.004) : d;
        }
        return wet > 0.02 ? drops(d, p, 2.0 + 4.0 * wet) : d;
    }
    if (i == 5) return snowflake(p);
    if (i == 6) return pinwheel(p);
    if (i == 7) return fog(p);
    if (i == 8) return moon(p - vec3(U[10].xy, 0.0), 1.08);
    if (i == 10) return drop(p);
    return dial(p);
}

// Distance from any point to the object, including squash, finger dents and melting between forms.
float reachOf(vec3 p) {
    vec3 z = p - U[7].xyz;
    float dent = U[7].w * 0.20 * exp(-dot(z, z) * 9.0);
    p = local(p);
    float d = scene(int(U[3].y), p);
    if (U[0].w < 1.0) {
        vec4 to = C;
        float a = scene(int(U[3].x), p), s = smoothstep(0.0, 1.0, U[0].w);
        // The sun keeps notes for its rays where others keep their colour. As vapour it needs a real one.
        if (s > 0.18 && C.w > 3.9 && C.w < 4.4) C.xyz = vec3(1.0, 0.86, 0.52);
        if (s < 0.82 && to.w > 3.9 && to.w < 4.4) to.xyz = vec3(1.0, 0.86, 0.52);
        // Between two forms everything turns to vapour, so materials never jump.
        C = vec4(mix(C.xyz, to.xyz, s), s < 0.18 ? C.w : s > 0.82 ? to.w : 2.0);
        // Halfway through, both forms are pulled into one ball.
        d = mix(mix(a, d, s), length(p) - 0.62, 2.2 * s * (1.0 - s));
    }
    return (d + dent) / (1.0 + 0.8 * (U[9].x + U[9].y));
}

// What a shiny surface reflects: the sky, a bright horizon and two large studio lamps with crisp edges.
vec3 studio(vec3 r) {
    float day = U[1].w;
    vec3 c = mix(mix(U[4].xyz, U[5].xyz, 0.5) * 0.80, U[5].xyz, smoothstep(-0.7, -0.05, r.y));
    c = mix(c, U[4].xyz * 0.92, smoothstep(0.0, 0.75, r.y));
    c += 0.25 * exp(-r.y * r.y * 60.0) * mix(U[5].xyz, vec3(1.0), 0.5);
    // The big lamp hangs up on the left, the thin one stands on the right.
    float across = dot(r, normalize(vec3(0.86, 0.10, 0.50)));
    float key = smoothstep(0.28, 0.33, 0.62 - abs(across + 0.36)) * smoothstep(0.42, 0.47, r.y) * (1.0 - smoothstep(0.84, 0.89, r.y));
    float strip = smoothstep(0.93, 0.95, dot(r, normalize(vec3(0.95, 0.05, 0.10))));
    return (c + key * 1.5 + strip * 0.45) * mix(0.62, 1.0, day);
}

// How much light reaches a point past the rest of the object.
float shadeAt(vec3 p, vec3 L) {
    float t = 0.05, open = 1.0;
    for (int i = 0; i < 10; i++) {
        float d = reachOf(p + L * t);
        open = min(open, 7.0 * d / t);
        t += clamp(d, 0.03, 0.16);
        if (open < 0.02 || t > 1.1) break;
    }
    return smoothstep(0.0, 1.0, clamp(open, 0.0, 1.0));
}

float grain(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = 0.0;
    for (int k = 0; k < 8; k++) {
        vec3 o = vec3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1));
        vec3 w = (vec3(1.0) - o) * (vec3(1.0) - f) + o * f;
        a += w.x * w.y * w.z * hash(i + o + 40.0);
    }
    return a;
}
float clouds(vec3 p) { return grain(p) * 0.53 + grain(p * 2.1 + 5.2) * 0.28 + grain(p * 4.3 + 1.7) * 0.13 + grain(p * 8.7) * 0.06; }

// A few large, soft craters. x: how deep, y: light on the far rim.
vec2 craters(vec3 q) {
    vec4 c[8] = vec4[8]( vec4(-0.52, 0.62, 0.58, 0.24), vec4(0.62, 0.52, 0.58, 0.17), vec4(0.74, -0.36, 0.56, 0.21), vec4(-0.80, -0.10, 0.58, 0.13),
                    vec4(-0.40, -0.74, 0.54, 0.18), vec4(0.16, 0.88, 0.42, 0.12), vec4(0.26, -0.88, 0.38, 0.12), vec4(-0.10, 0.20, -0.97, 0.30) );
    vec2 sum = vec2(0.0);
    for (int i = 0; i < 8; i++) {
        vec3 v = q - c[i].xyz;
        float l = length(v) / c[i].w;
        if (l > 1.4) continue;
        float side = dot(v, vec3(0.7, -0.7, 0.0)) / c[i].w;
        sum.x += 1.0 - smoothstep(0.80, 1.0, l);
        sum.y += exp(-pow((l - 1.0) * 9.0, 2.0)) * side;
    }
    return sum;
}
// Sunlight on the whole screen. It is traced simply but honestly: direct light from the sun, plus one
// bounce off each edge of the screen, found by mirroring the sun behind that edge.
vec4 lightField(vec2 px, vec2 sun, float power, vec3 warm, float time) {
    vec2 size = U[11].xy;
    float unit = max(size.y, size.x), scale = U[11].w;
    vec2 to = px - sun;
    float r = length(to) / unit, a = atan(to.y, to.x);

    // Direct light, warm close to the sun and white further away, so that the sky never turns green.
    float direct = 0.62 * exp(-r * r * 34.0) + 0.34 * exp(-r * 3.4);
    // Long shafts that reach all the way to the edges.
    float shafts = pow(0.5 + 0.5 * cos(a * 5.0 + time * 0.05), 5.0) + 0.8 * pow(0.5 + 0.5 * cos(a * 8.0 - time * 0.037 + 2.0), 7.0)
                 + 0.6 * pow(0.5 + 0.5 * cos(a * 13.0 + time * 0.028 + 0.7), 9.0);
    shafts *= mix(0.22, 1.0, U[1].w);          // the moon only glows
    direct += shafts * 0.17 * exp(-r * 1.7) * smoothstep(0.03, 0.16, r);

    // The edges of the screen as polished glass: each lights up where the light lands on it. The corners are cut by
    // whatever frame is on top, a phone or a sheet, so nothing here depends on how round they are.
    vec2 ray = to / max(length(to), 1.0);
    float force = (0.75 + 0.25 * shafts) / (0.10 + r * r * 7.0), edge = 0.0;
    vec4 gap = vec4(px.x, size.x - px.x, px.y, size.y - px.y) / scale, facing = vec4(-ray.x, ray.x, -ray.y, ray.y);
    for (int i = 0; i < 4; i++) {
        float g = max(gap[i], 0.0);
        edge += min(max(facing[i], 0.0) * force, 2.2) * (0.26 * exp(-g / 2.2) + 0.24 * exp(-g / 9.0) + 0.15 * exp(-g / 48.0));
    }

    // One bounce: the light thrown back into the room by each edge.
    float bounce = 0.0;
    vec2 image[4] = vec2[4]( vec2(-sun.x, sun.y), vec2(2.0 * size.x - sun.x, sun.y), vec2(sun.x, -sun.y), vec2(sun.x, 2.0 * size.y - sun.y) );
    for (int i = 0; i < 4; i++) { float b = length(px - image[i]) / unit; bounce += 0.075 * exp(-b * b * 7.0); }

    float glow = clamp((direct + bounce) * power, 0.0, 1.0), rim = clamp(edge * power, 0.0, 1.0);
    vec3 colour = mix(warm, vec3(1.0), smoothstep(0.02, 0.22, r));
    float total = 1.0 - (1.0 - glow) * (1.0 - rim);
    return vec4(mix(colour, mix(vec3(1.0), warm, 0.35), rim / max(total, 0.001) * 0.6) * total, total);
}

// Light, shade and dusk on the whole screen, behind everything else.
vec4 roomLight(vec2 px) {
    float clear = share(0), partly = share(1), charge = share(4), flash = U[2].x;
    vec4 room = vec4(0.0);
    float moonlight = share(8) + share(9) * 0.6, sunlight = clear + partly * 0.72, up = 1.0 - U[10].z;
    if (sunlight + moonlight + charge * flash > 0.01 && U[12].z < 0.5) {
        vec2 at = clear + partly > 0.01 ? sunSeen(partly > clear).xy : U[10].xy + (share(9) > share(8) ? vec2(0.33, 0.31) : vec2(0.0));
        if (charge > 0.5) at = vec2(0.0, -0.6);
        vec2 lamp = U[8].xy + at * vec2(1.0, -1.0) * U[8].z / 1.34;
        float far = length(px - lamp) / max(U[11].x, U[11].y);
        // The side away from the sun sinks into deeper sky.
        float dark = smoothstep(0.25, 1.05, far) * 0.50 * sunlight * up;
        room = vec4(U[4].xyz * 0.80 * dark, dark);
        // iPhone Duo: when the closing phone lets the sun set, evening falls.
        float evening = U[10].z * clamp(sunlight * 1.4, 0.0, 1.0), h = px.y / U[11].y;
        vec3 dusk = h < 0.30 ? mix(vec3(0.106, 0.145, 0.376), vec3(0.49, 0.373, 0.69), h / 0.30)
                    : h < 0.50 ? mix(vec3(0.49, 0.373, 0.69), vec3(1.0, 0.604, 0.416), (h - 0.30) / 0.20)
                    : h < 0.66 ? mix(vec3(1.0, 0.604, 0.416), vec3(0.604, 0.42, 0.659), (h - 0.50) / 0.16)
                                : mix(vec3(0.604, 0.42, 0.659), vec3(0.165, 0.184, 0.431), (h - 0.66) / 0.34);
        room = vec4(dusk * evening, evening) + room * (1.0 - evening);
        vec3 tone = sunlight > moonlight ? mix(vec3(1.0, 0.92, 0.72), vec3(1.0, 0.60, 0.36), U[10].z) : vec3(0.70, 0.79, 1.0);
        vec4 lit = lightField(px, lamp, sunlight * up * up + moonlight * 0.42 + charge * flash * 0.55, tone, U[0].y);
        room = lit + room * (1.0 - lit.w);
    }
    return room;
}


void main() {
    C = vec4(1.0);
    dry = false;
    vec2 position = place();
    fall[0] = fall0; fall[1] = fall1; fall[2] = fall2;
    fall[3] = fall3; fall[4] = fall4; fall[5] = fall5;
    float day = U[1].w, flash = U[2].x;
    vec2 uv = (position - U[8].xy) / U[8].z * vec2(1.34, -1.34);

    // Below the fold lies a lake: the same picture, mirrored and seen through moving water.
    float mirror = 1.0, water = 0.0;
    vec3 waterColour = vec3(0.0);
    if (uv.y < U[8].w) {
        float depth = U[8].w - uv.y, v = 1.0 / (depth * 0.55 + 0.10), ice = U[9].z, time = U[0].y;
        float wave = (sin(v * 7.0 + time * 1.7 + sin(uv.x * 2.3 + time * 0.4) * 1.6) + 0.6 * sin(v * 12.0 - time * 2.3 + uv.x * 2.0))
                   * (0.010 + 0.030 * abs(U[2].z)) * (0.25 + depth) * (1.0 - ice);
        float ring = 0.0;
        for (int i = 0; i < 7; i++) {
            float f = float(i);
            if (f + 0.5 > U[2].y * 8.0) break;
            float k = time * 0.55 + f * 0.37, id = floor(k), age = fract(k);
            vec2 c = vec2(random(id + f * 7.1) * 2.6 - 1.3, 0.12 + random(id * 1.7 + f * 3.3) * 1.5);
            float l = length(vec2(uv.x - c.x, (depth - c.y) * (2.2 + 1.2 / (c.y + 0.4)))) - age * 0.7;
            ring += sin(l * 34.0) * exp(-abs(l) * 13.0) * (1.0 - age);
        }
        wave += ring * 0.035 * (1.0 - ice);
        uv.y = U[8].w + depth + wave * 1.6;
        uv.x += wave * 0.9;
        mirror = mix(0.62, 0.40, ice) * exp(-depth * 0.55);
        water = mix(0.16, 0.42, ice) * (0.75 + 0.25 * smoothstep(0.0, 0.5, depth));
        waterColour = mix(U[4].xyz * 0.75, vec3(0.96, 0.98, 1.0), ice) * mix(0.6, 1.0, day);
        float glint = max(0.0, wave * 22.0 + ring * 0.35) * (1.0 - ice);
        water += glint * 0.22 * exp(-depth * 0.8);
        waterColour = mix(waterColour, vec3(1.0), clamp(glint, 0.0, 1.0) * 0.7);
        float shore = exp(-depth * 46.0);
        water = clamp(mix(water, 0.75, shore * 0.55), 0.0, 1.0);
        waterColour = mix(waterColour, vec3(1.0), shore * 0.6);
    }
    vec3 eye = vec3(0.0, 0.0, 5.4), ray = normalize(vec3(uv, -5.4));

    // Walk along the ray until it touches the object, and remember the nearest miss for smooth edges.
    float t = 3.9, near = 1e3, nearT = t;
    bool hit = false;
    bool close = abs(uv.x - frame.x) < frame.z && abs(uv.y - frame.y) < frame.w && position.x > U[12].x && position.x < U[12].y;
    for (int i = 0; i < 80 && close; i++) {
        float d = reachOf(eye + ray * t);
        if (d / t < near) { near = d / t; nearT = t; }
        if (d < 0.0008) { hit = true; nearT = t; break; }
        t += d * 0.82;
        if (t > 7.0) break;
    }
    float pixel = 1.34 / U[8].z;
    float side = max(abs(uv.x), abs(uv.y));

    // Everything painted behind the object: glow, rays and the ripples of landed rain.
    vec4 back = vec4(0.0);
    float clear = share(0), partly = share(1), sunny = clear + partly * 0.75;
    if (sunny > 0.01) {
        vec3 at = sunSeen(partly > clear);
        vec2 q = uv - at.xy * 5.4 / (5.4 - at.z);
        float R = sunSize(partly > clear) * 5.4 / (5.4 - at.z), r = length(q), away = max(r - R * 0.96, 0.0), a = atan(q.y, q.x), time = U[0].y;
        float glow = 0.55 * exp(-away * 5.0) + 0.26 * exp(-away * 2.0);
        glow *= sunny * (U[12].z > 0.5 ? 1.0 - smoothstep(0.80, 1.30, length(uv)) : U[12].w > 0.5 ? 1.0 - smoothstep(1.05, 1.72, length(uv)) : 1.0 - smoothstep(1.2, 2.2, length(uv)));
        glow *= 1.0 - U[13].w;
        // Peach, not lemon: yellow light over a blue sky would turn green.
        vec3 air = mix(vec3(1.0, 0.84, 0.60), vec3(1.0, 0.97, 0.93), clamp(away * 2.2, 0.0, 1.0));
        air = mix(air, vec3(1.0, 0.62, 0.34), 0.85 * U[10].z);
        back = vec4(air * glow, glow * 0.94);
    }
    float lunar = share(8) + share(9) * 0.6;
    if (lunar > 0.01) {
        vec2 q = uv - U[10].xy - (share(9) > share(8) ? vec2(0.33, 0.31) : vec2(0.0));
        float halo = (1.0 - U[13].w) * 0.22 * lunar * exp(-max(length(q) - 0.62, 0.0) * 3.2) * (1.0 - smoothstep(0.8, 1.3, length(uv)));
        back += vec4(vec3(0.72, 0.80, 1.0) * halo, halo * 0.5);
    }
    float charge = share(4);
    if (charge > 0.01) {
        float l = max(boltOutline(uv), 0.0), glow = charge * 0.95 * flash * (0.7 * exp(-l * 9.0) + 0.3 * exp(-l * 2.6)) * (1.0 - smoothstep(0.9, 1.3, length(uv)));
        back += vec4(vec3(0.95, 0.88, 1.0) * glow, glow * 0.4);
    }
    float wetGround = lake() ? 0.0 : share(3) * smoothstep(0.0, 0.2, U[2].y);
    if (wetGround > 0.01 && uv.y < -0.8) {
        // Rings on a film of water that is only visible where drops land.
        vec2 ground = vec2(uv.x, (uv.y + 1.14) * 5.2);
        float rings = 0.0;
        for (int i = 0; i < 6; i++) {
            float f = float(i);
            if (f >= 2.0 + 4.0 * U[2].y) break;
            vec3 d = rain(f);
            float l = length(ground - vec2(d.x + U[2].z * 0.55, -d.z * 2.0)), age = d.y;
            rings += exp(-pow((l - age * 0.42) * 30.0, 2.0)) * (1.0 - age) * (1.0 - age);
            rings += 0.5 * exp(-pow((l - age * 0.26) * 34.0, 2.0)) * (1.0 - age) * (1.0 - age);
        }
        float a = clamp(rings, 0.0, 1.0) * 0.75 * wetGround * (1.0 - smoothstep(0.7, 1.1, length(ground * vec2(1.0, 0.8))));
        back += vec4(a);
    }

    // The object itself. Vapour gets a soft edge, everything else a crisp one.
    vec4 front = vec4(0.0);
    float miss = hit ? 0.0 : near * 5.4;
    if (miss < 0.05) {
        vec3 p = eye + ray * nearT;
        reachOf(p);
        vec4 m = C;
        bool vapour = m.w > 1.5 && m.w < 2.5;
        dry = vapour;         // the drops hang below the cloud and never shade it
        // The pinwheel's distances are measured shorter than they are.
        float edge = pixel * mix(1.4, 0.7, share(6));
        float alpha = hit ? 1.0 : clamp(1.0 - miss / edge, 0.0, 1.0);
        if (alpha > 0.0) {
            vec2 e = vec2(1.0, -1.0) * (vapour ? 0.004 : 0.0012);
            vec3 n = normalize(e.xyy * reachOf(p + e.xyy) + e.yyx * reachOf(p + e.yyx)
                               + e.yxy * reachOf(p + e.yxy) + e.xxx * reachOf(p + e.xxx));
            vec3 V = -ray, L = normalize(vec3(-0.45, 0.85, 0.55)), H = normalize(L + V), R = reflect(ray, n);
            // Pixels that only touch the edge take the colour just inside it, otherwise they shine like an outline.
            float facing = clamp(dot(n, V), hit ? 0.0 : 0.45, 1.0), rim = pow(1.0 - facing, 4.0), lit = dot(n, L);
            vec3 key = mix(vec3(0.80, 0.85, 1.0), vec3(1.0, 0.98, 0.94), day), c;

            if (m.w > 3.9) {
                if (m.w > 4.9) c = mix(vec3(1.0), m.xyz, smoothstep(0.1, 0.8, 1.0 - facing) * (1.0 - 0.7 * flash));
                else if (m.w > 4.5) c = mix(mix(U[5].xyz, m.xyz, 0.75), vec3(1.0), 0.45 * facing) + studio(R) * rim * 0.4;
                else {
                    // The sun: a warm, soft ball that glows from inside. No lamps and no gloss, so it isn't a toy.
                    float up = dot(n, normalize(vec3(-0.42, 0.62, 0.66))), heat = U[13].x;
                    if (m.w > 4.1) {
                        // A ray: cream where it is born, orange where it ends.
                        c = mix(vec3(1.0, 0.88, 0.48), vec3(1.0, 0.62, 0.17), smoothstep(0.0, 1.0, m.x));
                        c = mix(c, mix(vec3(1.0, 0.60, 0.16), vec3(0.96, 0.20, 0.10), m.x), heat);
                        c = mix(c * vec3(0.98, 0.86, 0.74), c + vec3(0.03, 0.08, 0.12), smoothstep(-0.4, 0.9, up));
                    } else {
                        c = mix(vec3(1.0, 0.52, 0.13), vec3(1.0, 0.70, 0.17), smoothstep(-0.75, 0.15, up));
                        c = mix(c, vec3(1.0, 0.82, 0.30), smoothstep(-0.05, 0.72, up));
                        c = mix(c, vec3(1.0, 0.93, 0.58), smoothstep(0.55, 1.05, up));
                        c = mix(c, vec3(1.0, 0.86, 0.50), pow(1.0 - facing, 2.6) * 0.75);         // light wraps around the edge
                        // Anger rises from below, like mercury.
                        c = mix(c, mix(vec3(0.93, 0.20, 0.10), vec3(1.0, 0.46, 0.20), smoothstep(-0.7, 0.9, up)), heat * (0.80 - 0.35 * n.y));
                    }
                    c = mix(c, c * vec3(1.0, 0.68, 0.56), 0.75 * U[10].z);                    // low sun
                }
            } else if (m.w > 2.9) {
                // Water and ice: mostly clear. You see the sky through it upside down, a dark top and a bright belly.
                bool ice = m.w > 3.2 && m.w < 3.6, filled = m.w > 3.6;
                vec3 deep = U[4].xyz * mix(0.70, 0.72, day), bright = mix(U[5].xyz, vec3(1.0), 0.55);
                float up = n.y * 0.75 + n.x * 0.25;
                c = mix(bright, deep, smoothstep(-0.65, 0.75, up));
                if (filled) c = mix(c, m.xyz, 0.62);
                if (ice) c = mix(c, m.xyz, 0.45) + 0.08 * max(lit, 0.0);
                float shine = pow(max(dot(n, H), 0.0), 90.0) + 0.55 * smoothstep(0.80, 0.97, dot(n, normalize(vec3(0.45, -0.75, 0.5))));
                float body = ice ? 0.66 : filled ? 0.82 : 0.34;
                vec3 mirrorLight = studio(R) * (0.05 + 0.95 * pow(1.0 - facing, 4.0));
                c = mix(c, vec3(1.0), clamp(shine, 0.0, 1.0)) + mirrorLight * (ice ? 0.30 : 0.65);
                if (ice) c *= 0.80 + 0.30 * smoothstep(-0.4, 0.8, lit);
                alpha *= clamp(body + pow(1.0 - facing, 2.0) * 0.75 + shine + dot(mirrorLight, vec3(0.33)) * 0.5, 0.0, 1.0);
            } else if (vapour) {
                // The cloud: pearl. Light sinks in and comes away again, and a thin clear coat reflects the studio.
                float ao = 0.0;
                for (int i = 1; i < 5; i++) { float h = 0.07 * float(i); ao += (h - reachOf(p + n * h)) / float(i); }
                ao = clamp(1.0 - ao * 1.35, 0.0, 1.0);
                vec3 to = L, warm = vec3(1.0);
                if (partly > 0.01) {
                    // The real sun lights the cloud, from wherever the finger holds it.
                    to = normalize(L * 0.75 + normalize(sunAt(true) + vec3(0.0, 0.2, 0.6) - p) * 0.55);
                    warm = mix(vec3(1.0), vec3(1.04, 0.99, 0.93), partly);
                }
                float soak = smoothstep(-0.45, 1.10, dot(n, to)) * mix(0.55, 1.0, shadeAt(p + n * 0.012, to));
                vec3 under = m.xyz * mix(mix(U[4].xyz, vec3(1.0), 0.55), vec3(0.42, 0.46, 0.66), 1.0 - day);
                c = mix(under * mix(0.74, 1.0, ao), m.xyz * mix(vec3(0.80, 0.84, 0.98), vec3(0.94, 0.955, 0.98), day) * warm * mix(0.80, 1.0, ao), soak);
                c += U[5].xyz * 0.16 * (1.0 - smoothstep(-1.0, 0.1, n.y)) * ao * mix(0.3, 1.0, day);   // light from below
                float fresnel = 0.035 + 0.965 * pow(1.0 - facing, 5.0);
                // A broad satin sheen instead of hard lamp reflections, so it stays a cloud and not a balloon.
                float sheen = pow(max(dot(n, H), 0.0), 14.0) * 0.10 + pow(max(dot(n, normalize(vec3(0.75, 0.15, 0.65))), 0.0), 22.0) * 0.05;
                c += mix(U[5].xyz, vec3(1.0), 0.5) * (fresnel * 0.20 * ao * ao * ao + sheen) * mix(0.45, 1.0, day);
                if (partly > 0.01) {
                    vec3 behind = normalize(sunAt(true) - p);
                    c += vec3(1.0, 0.70, 0.30) * partly * 0.55 * pow(max(dot(n, behind), 0.0), 3.0) * pow(1.0 - facing, 1.2);
                }
                c += flash * 0.22 * (0.4 + 0.6 * max(-n.y, 0.0)) * vec3(0.95, 0.90, 1.0);   // lit from below by the lightning
            } else if (m.w < 0.0) {
                // The moon: soft and pale, lit from the side of the current phase. The dark side stays a dim blue.
                vec3 q = n;
                q.xz = turn(q.xz, U[3].z * 0.6 + U[10].x * 1.2);
                q.yz = turn(q.yz, U[10].y * 1.2);
                vec2 hole = craters(q);
                vec3 sunward = normalize(U[6].xyz + vec3(-0.45 - U[10].x * 0.9, 0.40 - U[10].y * 0.9, 0.0));
                float phase = smoothstep(-0.22, 0.62, dot(n, sunward));
                c = mix(vec3(0.34, 0.40, 0.68), vec3(1.0, 0.965, 0.86), phase);
                c *= 1.0 - 0.13 * hole.x;
                c += hole.y * mix(0.04, 0.10, phase) * vec3(1.0, 0.96, 0.86);
                c = mix(c, vec3(0.72, 0.80, 1.0), pow(1.0 - facing, 3.0) * 0.45);
            } else {
                float ao = 0.0;
                for (int i = 1; i < 4; i++) { float h = 0.07 * float(i); ao += (h - reachOf(p + n * h)) / float(i); }
                ao = clamp(1.0 - ao * 1.8, 0.35, 1.0);
                vec3 shade = mix(U[4].xyz, vec3(1.0), 0.45) * mix(0.55, 0.92, day);
                c = m.xyz * mix(shade, key, smoothstep(-0.5, 0.8, lit)) * mix(0.72, 1.0, ao);
                bool fabric = m.w < 0.1;
                c *= mix(fabric ? 0.80 : 0.62, 1.0, shadeAt(p + n * 0.01, L));
                if (fabric) c += mix(U[5].xyz, vec3(1.0), 0.5) * pow(1.0 - facing, 3.0) * 0.22 * mix(0.4, 1.0, day);     // soft fuzz, no shine
                else c += studio(R) * (0.04 + 0.40 * pow(1.0 - facing, 5.0)) * (0.35 + 0.65 * m.w) + max(studio(R) - 0.95, 0.0) * 0.30 * m.w;
            }
            // The face, painted onto the object so that it turns and bends with it.
            int form = U[0].w > 0.5 ? int(U[3].y) : int(U[3].x);
            float shown = smoothstep(0.75, 0.98, share(form));
            bool skin = m.w > 4.1 ? m.w > 4.5 && m.w < 4.9 : form == 5 ? m.w < 0.5 && m.y > 0.95 && m.z > 0.95 : form == 6 || form == 11 ? m.w > 3.9
                      : form == 3 || form == 4 ? vapour : form == 9 ? m.w < 0.0 : form == 1 ? m.w > 3.9 : true;
            if (shown > 0.0 && skin) {
                vec3 q = head(form, local(p));
                float size = form == 1 ? 0.42 : form == 2 ? 0.70 : form < 5 ? 0.63 : form == 5 ? 0.40 : form == 6 ? 0.24 : form == 9 ? 0.50 : form == 10 ? 0.80 : form == 11 ? 0.30 : 0.52;
                if (q.z > 0.0) {
                    vec3 look = face(q.xy, mood(form), pixel * 0.8 / size) * shown;
                    bool warm = form < 2 || form == 6 || form == 7 || form == 11;
                    c = mix(c, warm ? vec3(1.0, 0.45, 0.24) : vec3(1.0, 0.56, 0.62), look.z * (form < 2 ? 0.38 * (1.0 - U[13].x) : form == 4 ? 0.20 : 0.42));
                    c = mix(c, warm ? vec3(0.30, 0.12, 0.06) : form == 4 ? vec3(0.11, 0.08, 0.22) : vec3(0.13, 0.17, 0.34), look.x);
                    c = mix(c, vec3(1.0, 0.99, 0.96), clamp(look.y, 0.0, 1.0));
                    alpha = max(alpha, look.x * (hit ? 1.0 : 0.0));
                }
            }
            // A trace of noise hides banding in the soft gradients.
            c += (fract(sin(dot(position, vec2(12.9898, 78.233))) * 43758.5) - 0.5) / 255.0;
            front = vec4(clamp(c, 0.0, 1.0) * alpha, alpha);
        }
    }

    // Mist: soft bands of light drifting in front of the pale sun. A tap parts them.
    float misty = share(7);
    if (misty > 0.01) {
        for (int i = 0; i < 5; i++) {
            float f = float(i), y = 0.40 - f * 0.27, time = U[0].y;
            y += sign(y + 0.01) * kick() * 0.30 + 0.02 * sin(time * 0.4 + f * 2.0);
            float x = uv.x - 0.20 * sin(time * 0.16 + f * 1.7) - (CHANCE_A[int(f + 0.5)] - 0.5) * 0.5;
            float curl = 0.035 * sin(x * 4.0 + time * 0.3 + f * 3.0);
            float reach = 0.80 + 0.30 * CHANCE_B[int(f + 0.5)];
            float band = exp(-pow((uv.y - y - curl) / (0.125 + 0.05 * CHANCE_C[int(f + 0.5)]), 2.0)) * (1.0 - smoothstep(reach * 0.35, reach * 1.15, abs(x)));
            float a = clamp(band * (0.55 + 0.16 * f), 0.0, 0.96) * misty;
            front = vec4(mix(U[5].xyz, vec3(1.0), 0.75) * a, a) + front * (1.0 - a);
        }
    }

    // Small signs of life around the characters.
    float time = U[0].y;
    float night = (1.0 - U[13].w) * max(share(8), share(9)) * (1.0 - smoothstep(0.1, 0.4, abs(kick())));
    if (night > 0.01 && uv.x > 0.2 && uv.y > 0.2) {
        // Z z z
        for (int i = 0; i < 3; i++) {
            float age = fract(time * 0.16 + float(i) / 3.0), size = 0.035 + 0.050 * age;
            vec2 z = uv - U[10].xy - vec2(0.56 + 0.30 * age + 0.04 * sin(age * 9.0), 0.44 + 0.62 * age) - share(9) * vec2(0.14, 0.10);
            z = turn(z, 0.25 * sin(age * 7.0)) / size;
            float d = min(min(line2(z, vec2(-1.0, 1.0), vec2(1.0, 1.0), 0.24), line2(z, vec2(1.0, 1.0), vec2(-1.0, -1.0), 0.24)), line2(z, vec2(-1.0, -1.0), vec2(1.0, -1.0), 0.24)) * size;
            float a = (1.0 - smoothstep(-pixel, pixel, d)) * night * 0.85 * smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(0.65, 1.0, age));
            front = vec4(vec3(0.86, 0.90, 1.0) * a, a) + front * (1.0 - a);
        }
    }
    float steam = clear * smoothstep(0.45, 0.9, U[13].x);
    if (steam > 0.01 && uv.y > -0.2) {
        // An angry sun lets off steam on both sides, in time with its fits.
        for (int i = 0; i < 6; i++) {
            float f = float(i), way = i < 3 ? -1.0 : 1.0, age = fract(time * 0.62 + fract(f * 0.333) + (i < 3 ? 0.0 : 0.17));
            vec2 at = U[10].xy + vec2(way * (0.50 + 0.42 * sqrt(age)), 0.40 + 0.52 * age);
            float d = length(uv - at) - (0.055 + 0.110 * age);
            float a = (1.0 - smoothstep(-0.075, 0.02, d)) * steam * 0.80 * smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.35, 1.0, age));
            front = vec4(vec3(a), a) + front * (1.0 - a);
        }
    }
    float cold = share(5);
    if (cold > 0.01) {
        // Breath in the cold air.
        float age = fract(time * 1.25 / 6.2832 + 0.35);
        vec2 at = vec2(0.16 + 0.34 * age, 0.10 + 0.16 * age), d = (uv - at) / vec2(1.5, 1.0);
        float a = exp(-dot(d, d) / (0.0016 + 0.010 * age)) * cold * 0.60 * smoothstep(0.0, 0.2, age) * (1.0 - smoothstep(0.4, 0.9, age));
        front = vec4(vec3(a), a) + front * (1.0 - a);
    }

    vec2 g = vec2(uv.x * 1.2, (uv.y + 1.19) * 13.0);
    float grounded = clamp(1.0 - share(0) - share(7) - share(8) - share(3), 0.0, 1.0);
    float shadow = lake() || side > 1.34 ? 0.0 : exp(-dot(g, g) * 1.6) * 0.10 * grounded;
    vec4 colour = front + (back + vec4(U[4].xyz * 0.12 * shadow, shadow)) * (1.0 - front.w);
    vec4 room = U[12].w > 0.5 ? vec4(0.0) : roomLight(position);
    colour += room * (1.0 - clamp(colour.w, 0.0, 1.0));
    if (water > 0.0) { colour *= mix(1.0, mirror, clamp(front.w + back.w, 0.0, 1.0)); colour += vec4(waterColour * water, water) * (1.0 - min(colour.w, 1.0)); }
    result = colour;
}
