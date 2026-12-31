#version 440
// Genie: the window is poured into the Dock through a fixed funnel.
//   1. the funnel forms: the lower edge is drawn down to the Dock while the sides bend into an S
//   2. the window's top edge travels down the funnel. The rows at the top keep their proportions;
//      the ones further down are packed tighter the narrower the funnel gets there
//   3. it ends exactly on the Dock thumbnail (same size, same place), so the hand-over is unseen
// Item geometry = the window; (tx, ty) = thumbnail centre relative to it, tw / th = its size.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 coord;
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
const int N = 28;
float quad(float t) { t = clamp(t, 0.0, 1.0); return t < 0.5 ? 2.0 * t * t : 1.0 - 2.0 * (1.0 - t) * (1.0 - t); }
// soft start, still moving when it reaches the Dock (backwards: shoots out, then settles)
float travel(float t) { t = clamp(t, 0.0, 1.0); return t * t * (2.0 - t); }

float bend;     // how far the funnel has formed
float yEnd;     // where the funnel reaches the thumbnail's width
float side(float y) {
    float s = clamp(y / max(yEnd, 1.0), 0.0, 1.0);
    return bend * s * s * (3.0 - 2.0 * s);
}
float rel(float y) { return mix(1.0, tw / ww, side(y)); }     // width there / full width

void main() {
    coord = qt_MultiTexCoord0;
    float u = coord.x, v = coord.y;
    bend = quad(progress / 0.45);
    yEnd = ty - th * 0.5;
    float top = mix(0.0, yEnd, travel((progress - 0.10) / 0.90));
    float bottom = mix(wh, ty + th * 0.5, quad(progress / 0.45));
    float dy = (bottom - top) / float(N);

    // Row height ∝ width^g. Find the g that gives the topmost rows their true proportions.
    float wtop = rel(top), want = wh * wtop, lo = 0.0, hi = 1.5;
    for (int j = 0; j < 9; j++) {
        float g = 0.5 * (lo + hi), sum = 0.0;
        for (int i = 0; i < N; i++) sum += dy * pow(rel(top + (float(i) + 0.5) * dy), -g);
        if (sum * pow(wtop, g) < want) lo = g; else hi = g;
    }
    float g = 0.5 * (lo + hi), total = 0.0;
    for (int i = 0; i < N; i++) total += dy * pow(rel(top + (float(i) + 0.5) * dy), -g);
    float need = v * total, acc = 0.0, y = bottom;
    for (int i = 0; i < N; i++) {
        float d = dy * pow(rel(top + (float(i) + 0.5) * dy), -g);
        if (acc + d >= need) { y = top + (float(i) + clamp((need - acc) / max(d, 1e-9), 0.0, 1.0)) * dy; break; }
        acc += d;
    }
    float k = side(y);
    gl_Position = qt_Matrix * vec4(mix(0.0, tx - tw * 0.5, k) + u * mix(ww, tw, k), y, 0.0, 1.0);
}
