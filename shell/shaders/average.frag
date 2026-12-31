#version 440
// Shrinks a picture by averaging every source pixel that falls into a screen pixel, as the
// mac-motion plugin does while a window lands: the tile then looks exactly like what landed on it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 texSize;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 size = vec2(abs(dFdx(qt_TexCoord0.x)), abs(dFdy(qt_TexCoord0.y)));
    ivec2 n = ivec2(clamp(ceil(size * texSize), vec2(1.0), vec2(8.0)));
    vec4 sum = vec4(0.0);
    for (int j = 0; j < n.y; j++)
        for (int i = 0; i < n.x; i++)
            sum += texture(source, qt_TexCoord0 + ((vec2(float(i), float(j)) + 0.5) / vec2(n) - 0.5) * size);
    fragColor = sum / float(n.x * n.y) * qt_Opacity;
}
