#version 300 es
precision highp float;
in vec2 q;
in vec2 seat;
flat in vec3 look;
uniform vec4 top;
uniform vec4 bottom;
out vec4 result;
vec4 glassColour(vec2 q, vec2 seat, vec3 look, vec3 top, vec3 bottom, float soft) {
    // No two drops are perfectly round, and gravity makes them heavier below.
    float a = atan(q.y, q.x), seed = look.y * 6.28;
    float wobble = 1.0 + 0.055 * sin(a * 2.0 + seed) + 0.040 * sin(a * 3.0 + seed * 1.7);
    q.x *= 1.0 + 0.10 * (0.0 - q.y);
    float r = length(q) * wobble;
    float inside = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, r);
    // The shape follows the way it runs, the light always comes from above.
    float c0 = cos(look.z), s0 = sin(look.z);
    q = vec2(q.x * c0 - q.y * s0, q.x * s0 + q.y * c0);

    // Surface of a flat bead of water.
    float slope = clamp(r, 0.0, 1.0);
    vec2 lean = q / max(length(q), 0.001) * pow(slope, 2.2);
    // A bead works like a fisheye lens: it shows the whole sky, upside down.
    float seen = clamp(1.0 - seat.y * 0.35 - 0.32 - lean.y * 0.55, 0.0, 1.0);
    vec3 c = mix(top * 0.80, mix(bottom, vec3(1.0), 0.35), smoothstep(0.05, 0.95, 1.0 - seen));
    float edge = smoothstep(0.62, 1.0, slope);
    c *= 1.0 - 0.30 * edge * (1.0 - smoothstep(-0.9, 0.5, q.y / max(slope, 0.01)));
    float glint = exp(-dot(q - vec2(-0.34, -0.42), q - vec2(-0.34, -0.42)) * 26.0);
    float belly = smoothstep(0.55, 0.92, slope) * (1.0 - smoothstep(0.92, 1.0, slope)) * smoothstep(0.35, 1.0, q.y);
    c = mix(c, vec3(1.0), clamp(glint * 1.1 + belly * 0.75, 0.0, 1.0));
    float alpha = inside * clamp(0.30 + 0.50 * edge + glint + belly * 0.6, 0.0, 1.0);

    // A hint of shadow on the screen below the bead.
    vec2 below = q - vec2(0.0, 0.10);
    float shadow = (1.0 - smoothstep(0.75, 1.25, length(below))) * 0.13 * (1.0 - inside);
    return vec4(c * alpha, alpha + shadow) * look.x;
}

void main() {
    float soft = max(length(vec2(dFdx(q.x), dFdy(q.y))), 0.004);
    result = glassColour(q, seat, look, top.xyz, bottom.xyz, soft);
}
