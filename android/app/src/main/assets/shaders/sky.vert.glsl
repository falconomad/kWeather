#version 300 es
precision highp float;
uniform vec4 size;    // width and height in points, time, sideways lean
uniform vec4 look;    // 0 stars, 1 rain, 2 snow; wind; strength of the stars; how many drops or flakes, the last one in part
out vec2 q;
flat out vec3 shape;
// The clock of the sky starts again after an hour. Everything moves a whole number of rounds in that time, so nobody can see it.
float wholeRounds(float speed) { return round(speed * 3600.0) / 3600.0; }
float skyRandom(float i, float k) { return fract(sin(i * 12.9898 + k * 78.233) * 4375.85453); }

void main() {
    float i = float(gl_InstanceID), time = size.z, lean = size.w, a = skyRandom(i, 1.0), b = skyRandom(i, 2.0), c = skyRandom(i, 3.0);
    vec2 from, tail = vec2(0.0, -0.001);
    float radius, glow;
    if (look.x < 0.5) {
        from = vec2(a, b * 0.75) * size.xy;
        radius = 0.6 + c * 1.1;
        glow = look.z * (0.35 + 0.5 * abs(sin(time * 0.80023347 + c * 9.0))) * (1.0 - b * 0.525);
    } else {
        bool snow = look.x > 1.5;
        float near = 0.4 + c * 0.6, fall = fract(b + time * wholeRounds((snow ? 0.07 : 1.05) * near));
        float sway = snow ? sin(time * 0.90058989 + i) * 0.02 : 0.0;
        float across = a + sway + fall * (look.y / (snow ? 90.0 : 300.0) + lean * (snow ? 0.5 : 1.6));
        from = vec2(fract(across), fall * 1.06 - 0.03) * size.xy;
        radius = snow ? 1.0 + near * 2.4 : 0.65 * near;
        glow = snow ? 0.35 + 0.5 * near : 0.16 + 0.22 * near;
        glow *= clamp(look.w - i, 0.0, 1.0);
        if (!snow) tail = vec2(-(look.y * 0.06 + lean * 15.0), -20.0) * near;
    }
    float reach = length(tail), pad = radius + 1.0;
    vec2 along = tail / reach, side = vec2(-along.y, along.x);
    
    q = vec2(gl_VertexID % 2 == 0 ? -pad : reach + pad, gl_VertexID < 2 ? -pad : pad);
    shape = vec3(reach, radius, glow);
    vec2 p = (from + along * q.x + side * q.y) / size.xy;
    gl_Position = vec4(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, 0.0, 1.0);
    
}

