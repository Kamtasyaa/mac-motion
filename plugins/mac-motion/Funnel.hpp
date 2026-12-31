#pragma once
// The genie's shape: a window poured into the Dock through a fixed funnel. Pure maths, no Hyprland.
//   the funnel forms while the lower edge is drawn down to the Dock; the top edge then travels down
//   it. Row height ∝ width^g, with g found so the topmost rows keep their true proportions (or the
//   title bar would stretch). At p = 1 the window is exactly the Dock's thumbnail.
#include <algorithm>
#include <cmath>
#include <vector>

namespace Funnel {
    struct SBox {
        double x = 0, y = 0, w = 0, h = 0;
    };
    struct SRow {
        double y, left, right, v; // the window's own edges at this height, and which row of it is here
    };
    constexpr int    N    = 96;
    constexpr double BEND = 0.60, START = 0.08; // funnel done at BEND, the top edge leaves at START

    inline double clamp01(double t) {
        return std::clamp(t, 0.0, 1.0);
    }
    inline double quad(double t) {
        t = clamp01(t);
        return t < 0.5 ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t);
    }
    inline double travel(double t) {
        t = clamp01(t);
        return t * t * (2 - t);
    }

    // win: the window's frame at rest; to: the thumbnail it ends as
    inline std::vector<SRow> rows(const SBox& win, const SBox& to, double p) {
        const double bend = quad(p / BEND), yEnd = to.y - win.y, ratio = to.w / win.w;
        const auto   side = [&](double y) {
            const double s = clamp01(y / std::max(yEnd, 1.0));
            return bend * s * s * (3 - 2 * s);
        };
        const auto   rel    = [&](double y) { return 1 + (ratio - 1) * side(y); };
        const double top    = yEnd * travel((p - START) / (1 - START));
        const double bottom = win.h + (yEnd + to.h - win.h) * bend;
        const double dy     = (bottom - top) / N;

        double       w[N];
        for (int i = 0; i < N; i++)
            w[i] = std::log(rel(top + (i + 0.5) * dy));
        const double lw = std::log(rel(top)), want = win.h * rel(top);
        double       lo = 0, hi = 1.5;
        for (int j = 0; j < 14; j++) {
            const double g = 0.5 * (lo + hi);
            double       sum = 0;
            for (int i = 0; i < N; i++)
                sum += dy * std::exp(-g * w[i]);
            (sum * std::exp(g * lw) < want ? lo : hi) = g;
        }
        const double g = 0.5 * (lo + hi);
        double       total = 0;
        for (int i = 0; i < N; i++)
            total += std::exp(-g * w[i]);

        std::vector<SRow> out;
        out.reserve(N + 1);
        double acc = 0;
        for (int i = 0; i <= N; i++) {
            const double y = top + i * dy, k = side(y);
            const double left = (to.x - win.x) * k, width = win.w + (to.w - win.w) * k;
            out.push_back({win.y + y, win.x + left, win.x + left + width, total > 0 ? acc / total : 0});
            if (i < N)
                acc += std::exp(-g * w[i]);
        }
        return out;
    }

    // the Dock's other effect: the window just shrinks into its tile
    inline std::vector<SRow> shrink(const SBox& win, const SBox& to, double p) {
        const auto   mix = [p](double a, double b) { return a + (b - a) * p; };
        const double x = mix(win.x, to.x), y = mix(win.y, to.y), w = mix(win.w, to.w), h = mix(win.h, to.h);
        return {{y, x, x + w, 0}, {y + h, x, x + w, 1}};
    }
}
