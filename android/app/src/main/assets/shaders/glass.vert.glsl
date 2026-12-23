#version 300 es
precision highp float;
layout(location = 0) in vec4 drop;   // centre, radius, stretch
layout(location = 1) in vec4 way;    // opacity, seed, direction
uniform vec4 size;
out vec2 q;
out vec2 seat;
flat out vec3 look;
void main() {
    vec2 corner = vec2(float(gl_VertexID % 2), float(gl_VertexID / 2)) * 2.0 - 1.0;
    
    
    q = corner * 1.3;
    vec2 o = q * drop.z * vec2(1.0, drop.w);
    float c = cos(way.z), s = sin(way.z);
    vec2 p = drop.xy + vec2(o.x * c - o.y * s, o.x * s + o.y * c);
    seat = p / size.xy;
    gl_Position = vec4(seat.x * 2.0 - 1.0, 1.0 - seat.y * 2.0, 0.0, 1.0);
    look = way.xyz;
    
}

