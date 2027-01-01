#pragma once
// Shake the pointer and it grows, so you can find it. Pure maths, no Hyprland (tests/shake.cpp).
//
// A shake is strokes: straight, quick, each turning back on the one before. Three in a row start it and
// every further one makes it bigger, up to full size. It stays while the shaking goes on and goes back
// when the hand calms down. The size is on a spring, so shaking again half-way just carries on.
// Circles are not straight, slow back-and-forth is not quick, one fast move has no second stroke.
#include "Spring.hpp"
#include <algorithm>
#include <cmath>

namespace Shake {
    struct SConfig {
        double        size = 3.5;              // how many times as big; 1 = off
        Motion::SSpec grow{0.30, 0.90, 0.16}, shrink{0.36, 1.0, 0.18};
    };
    constexpr double LENGTH   = 45;   // px a stroke is long at least
    constexpr double SPEED    = 550;  // px/s over the whole stroke
    constexpr double STRAIGHT = 1.25; // way travelled / distance: a half circle has 1.57
    constexpr double TURN     = -0.6; // cosine between a stroke and the next: back, not aside
    constexpr double PAUSE    = 0.40; // s between two turns: longer is no shake any more
    constexpr double HOLD     = 0.32; // s after the last turn before it goes back
    constexpr double WARP     = 700;  // px in one event: the pointer was put there, not moved
    constexpr int    START    = 3, FULL = 6;

    class CShake {
      public:
        // the pointer is at x, y at time t (seconds)
        void move(double x, double y, double t) {
            const double D = std::hypot(x - m_x, y - m_y);
            if (!m_any || t - m_t > 0.15 || D > WARP)
                begin(x, y, t, !m_any || D > WARP || t - m_turned > PAUSE);
            else if (D > 0) {
                m_way += D;
                if (const double OUT = std::hypot(x - m_from.x, y - m_from.y); OUT >= m_out) {
                    m_far    = {x, y, t};
                    m_out    = OUT;
                    m_outWay = m_way;
                } else if (std::hypot(x - m_far.x, y - m_far.y) >= std::max(5.0, 0.1 * m_out))
                    turned(x, y, t);
            }
            if (D > 0 || !m_any)
                m_t = t;
            m_any = true;
            m_x   = x;
            m_y   = y;
        }
        // not a shake, whatever it looked like (a button went down, a game took the pointer)
        void forget() {
            m_strokes = 0;
            m_any     = false;
        }
        // one frame on; true while there is something to draw
        bool step(double now, double dt, const SConfig& c) {
            if (m_strokes && now - m_turned > (m_strokes >= START ? HOLD : PAUSE))
                m_strokes = 0;
            const double GOAL = goal(c);
            const bool   UP   = GOAL > 1;
            if (UP != m_up) { // turned around: size and speed as they are
                m_lead = m_size;
                m_up   = UP;
            }
            m_size = Motion::follow(m_size, m_lead, GOAL, UP ? c.grow : c.shrink, dt);
            if (!UP && m_size.x < 1.006 && std::abs(m_size.v) < 0.15)
                m_size = m_lead = {1, 0};
            return active();
        }
        bool active() const {
            return m_strokes >= START || m_size.x != 1;
        }
        double size() const {
            return std::max(1.0, m_size.x);
        }
        double speed() const {
            return m_size.v;
        }
        int strokes() const {
            return m_strokes;
        }
        void stop() {
            forget();
            m_size = m_lead = {1, 0};
            m_up   = false;
        }

      private:
        struct SPoint {
            double x = 0, y = 0, t = 0;
        };
        double goal(const SConfig& c) const {
            if (m_strokes < START)
                return 1;
            const double T = std::min(1.0, double(m_strokes - START) / (FULL - START));
            return 1 + (c.size - 1) * (0.45 + 0.55 * T);
        }
        void begin(double x, double y, double t, bool anew) {
            m_from = m_far = {x, y, t};
            m_way = m_out = m_outWay = 0;
            if (anew)
                m_strokes = 0;
        }
        void turned(double x, double y, double t) {
            const double DX = (m_far.x - m_from.x) / m_out, DY = (m_far.y - m_from.y) / m_out, TIME = std::max(m_far.t - m_from.t, 1e-3);
            const bool   QUICK = m_out >= LENGTH && m_out / TIME >= SPEED && m_outWay <= STRAIGHT * m_out;
            const bool   BACK  = m_strokes && m_far.t - m_turned <= PAUSE && DX * m_dx + DY * m_dy <= TURN;
            m_strokes          = !QUICK ? 0 : BACK ? m_strokes + 1 : 1;
            m_turned           = m_far.t;
            m_dx               = DX;
            m_dy               = DY;
            const SPoint F     = m_far;
            begin(F.x, F.y, F.t, false);
            m_far = {x, y, t};
            m_way = m_outWay = m_out = std::hypot(x - F.x, y - F.y);
        }

        SPoint         m_from, m_far;                   // the stroke so far: its start, its farthest point
        double         m_out = 0, m_way = 0, m_outWay = 0; // that distance; the way travelled, now and there
        double         m_x = 0, m_y = 0, m_t = 0;
        double         m_dx = 0, m_dy = 0, m_turned = -10;
        int            m_strokes = 0;
        bool           m_any = false, m_up = false;
        Motion::SState m_size{1, 0}, m_lead{1, 0};
    };
}
