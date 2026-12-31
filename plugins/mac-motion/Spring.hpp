#pragma once
// Closed-form damped spring, mass 1. The same maths as shell/motion/spring.js (tests/ compares them).
#include <cmath>
#include <numbers>

namespace Motion {
    struct SSpec {
        double response = 0.4, damping = 1.0;
    };
    struct SState {
        double x = 0, v = 0;
    };
    inline SState step(SState s, double target, const SSpec& spec, double dt) {
        if (!(dt > 0))
            return s;
        if (!(spec.response > 0))
            return {target, 0};
        const double z = spec.damping, w = 2 * std::numbers::pi / spec.response, y = s.x - target, e = std::exp(-z * w * dt), d = 1 - z * z;
        if (std::abs(d) < 1e-6) {
            const double b = s.v + w * y;
            return {target + e * (y + b * dt), e * (s.v - b * w * dt)};
        }
        const double wd = w * std::sqrt(std::abs(d));
        const double c = d > 0 ? std::cos(wd * dt) : std::cosh(wd * dt), n = d > 0 ? std::sin(wd * dt) : std::sinh(wd * dt);
        return {target + e * (y * c + (s.v + z * w * y) / wd * n), e * (s.v * c - (z * w * s.v + w * w * y) / wd * n)};
    }
}
