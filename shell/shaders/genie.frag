#version 440
layout(location = 0) in vec2 coord;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float tx;
    float ty;
    float tw;
    float th;
    float ww;
    float wh;
    float radius;
};
layout(binding = 1) uniform sampler2D source;
// The capture has square corners: round them like the real window (gone by the time it is a
// thumbnail, which has none), and soften the curved sides by one pixel.
void main() {
    vec2 size = vec2(ww, wh), h = size * 0.5;
    float r = radius * (1.0 - smoothstep(0.7, 1.0, progress));
    vec2 q = abs(coord * size - h) - h + r;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    float aa = max(fwidth(d), 1e-4);
    float a = 1.0 - smoothstep(-aa, 0.0, d);
    fragColor = texture(source, coord) * qt_Opacity * a;
}
