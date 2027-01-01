// What is a shake and what isn't, and whether the size moves without a jump. tests/unit.sh
#include "../orchard/plugins/mac-motion/Shake.hpp"
#include <cstdio>
#include <functional>
#include <random>
#include <vector>
using namespace Shake;
int bad = 0;
struct R { double peak = 1, at = -1, end = 1, jump = 0, back = -1; };
struct P { double x, y; };
// way: the place at time t; moved for LEN s, HZ events a second, drawn at FPS
R go(std::function<P(double)> way, double len, double hz = 125, double fps = 60) {
    CShake s; SConfig c; R r; double t = 0, ev = 0, last = 1, lastV = 0; 
    for (int i = 0; t < len + 2; i++) {
        t = i / fps;
        for (; ev <= t && ev <= len; ev += 1 / hz) { const P p = way(ev); s.move(std::floor(p.x), std::floor(p.y), ev); }
        s.step(t, 1 / fps, c);
        if (s.size() > 1 && r.at < 0) r.at = t;
        r.peak = std::max(r.peak, s.size());
        r.jump = std::max(r.jump, std::abs(s.speed() - lastV) * 60 / fps * 1.0);
        if (r.peak > 1 && s.size() == 1 && r.back < 0 && t > len) r.back = t - len;
        last = s.size(); lastV = s.speed();
    }
    r.end = last; return r;
}
void want(const char* name, bool shake, R r) {
    const bool OK = shake ? r.peak > 3.3 && r.at < 0.95 && r.end == 1 && r.jump < 6 : r.peak == 1;
    bad += !OK;
    printf("%s %-44s peak %.2f  starts %.2f s  back after %.2f s  max dv/frame %.1f\n", OK ? "ok  " : "FAIL", name, r.peak, r.at, r.back, r.jump);
}
int main() {
    const double PI = std::numbers::pi;
    const auto swing = [&](double amp, double f, double ang = 0, double drift = 0) { return [=](double t) { const double d = amp * std::sin(2 * PI * f * t); return P{700 + d * std::cos(ang) + drift * t, 400 + d * std::sin(ang) + 12 * std::sin(9 * t)}; }; };
    want("shake sideways", true, go(swing(150, 3), 2.2));
    want("shake up and down", true, go(swing(120, 3, PI / 2), 2.2));
    want("shake aslant, small and quick", true, go(swing(50, 5, 0.7), 1.8));
    want("shake while walking across the screen", true, go(swing(140, 3.2, 0, 250), 2));
    want("shake, 1000 Hz mouse, 144 Hz screen", true, go(swing(150, 3), 2.2, 1000, 144));
    want("shake, trackpad 60 Hz", true, go(swing(130, 3), 2.2, 60));
    want("circles", false, go([&](double t) { return P{700 + 150 * std::cos(18 * t), 400 + 150 * std::sin(18 * t)}; }, 3));
    want("slow back and forth", false, go(swing(80, 0.7), 5));
    want("one fast move", false, go([](double t) { return P{100 + 2500 * std::min(t, .5), 300}; }, 1));
    want("there and back once", false, go([](double t) { return P{300 + 2500 * (t < .25 ? t : t < .5 ? .5 - t : 0), 300}; }, 1));
    want("tremble (6 px)", false, go(swing(6, 9), 3));
    want("zigzag reading down a page", false, go([&](double t) { return P{700 + 150 * std::sin(2 * PI * .9 * t), 100 + 120 * t}; }, 4));
    std::mt19937 g(3); std::uniform_real_distribution<> u(0, 1); int wrong = 0;   // everyday use: from target to target
    for (int k = 0; k < 400; k++) {
        std::vector<P> pt{{700, 400}}; for (int i = 0; i < 12; i++) pt.push_back({u(g) * 1536, u(g) * 864});
        const double T = 0.28 + u(g) * 0.5, MOVE = T * (0.6 + 0.3 * u(g));
        if (go([&](double t) { const int i = std::min(int(t / T), 11); const double q = std::min(1.0, (t - i * T) / MOVE), e = q * q * q * (q * (6 * q - 15) + 10); return P{pt[i].x + (pt[i+1].x - pt[i].x) * e, pt[i].y + (pt[i+1].y - pt[i].y) * e}; }, 12 * T).peak > 1) wrong++;
    }
    printf("%s 400 x 12 hurried moves between random places: %d looked like a shake\n", wrong <= 8 ? "ok  " : "FAIL", wrong); bad += wrong > 8;
    return bad != 0;
}
