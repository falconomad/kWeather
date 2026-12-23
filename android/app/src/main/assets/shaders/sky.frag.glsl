#version 300 es
precision highp float;
in vec2 q;
flat in vec3 shape;
out vec4 result;
void main() {
    float d = length(q - vec2(clamp(q.x, 0.0, shape.x), 0.0)) - shape.y;
    result = vec4(shape.z * (1.0 - smoothstep(-0.4, 0.5, d)));
}
