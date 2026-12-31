#pragma once
// Speed is kept when something is turned around half-way. Hyprland's own springs drive windows and
// Spaces, but lose it in three places, put right here once per frame, just before it is drawn:
//   · a window sent somewhere else while moving: a two-dimensional spring keeps the share of speed,
//     not the speed (hyprutils/animation/AnimatedVariable.hpp, operator=), and starts off wrongly
//   · another Space chosen while they slide: the sliding ones are first thrown to the screen edge
//   · fingers lifted from the trackpad: the slide starts again from standstill; and a slide can't be
//     caught with the fingers
// Everything else is left to Hyprland. The state it is given is always one it could have reached
// itself, so its own ending (callbacks, visibility) happens as usual.
#include <any>
#include <chrono>
#include <cmath>
#include <functional>
#include <list>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <unordered_map>
#include <vector>
// the spring's state inside an animated variable has no setter; same layout, only the access differs
#define private public
#define protected public
#include <hyprutils/animation/AnimatedVariable.hpp>
#include <hyprland/src/managers/input/UnifiedWorkspaceSwipeGesture.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#undef private
#undef protected
#include "Spring.hpp"
#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/state/WorkspaceState.hpp>
#include <hyprland/src/workspace/HLWorkspace.hpp>

namespace Momentum {
    using Clock = std::chrono::steady_clock;
    using Var   = PHLANIMVAR<Vector2D>;

    inline double seconds(Clock::duration d) {
        return std::chrono::duration<double>(d).count();
    }
    // the spring Hyprland uses for this variable, in our terms
    inline std::optional<Motion::SSpec> specOf(const Var& v) {
        if (!v || !v->isSpringCurve())
            return std::nullopt;
        const auto S = Animation::mgr()->getSpring(std::string{v->springNameFromSpec(v->getBezierName())});
        if (!S || S->stiffness <= 0 || S->mass <= 0)
            return std::nullopt;
        const double W = std::sqrt(S->stiffness / S->mass);
        return Motion::SSpec{2 * std::numbers::pi / W, S->damping / (2 * S->mass * W)};
    }

    // ---- windows: position and size ----------------------------------------------------------------
    struct STrack {
        Vector2D          x, v, goal;
        Clock::time_point at;
        bool              seen = false, ours = false;
    };
    struct SWindowTrack {
        STrack pos, size;
    };
    inline std::map<PHLWINDOWREF, SWindowTrack> g_windows;

    inline bool follow(STrack& t, const Var& var) { // true: the value was changed
        const auto NOW  = Clock::now();
        const auto SPEC = specOf(var);
        if (!SPEC || !var->isBeingAnimated()) {
            t.seen = t.ours = false;
            return false;
        }
        const double   DT    = seconds(NOW - t.at);
        const Vector2D GOAL  = var->m_Goal, BEGUN = var->m_Begun;
        const double   SPEED = t.v.size(), LOOSE = 2 + SPEED * 0.034;
        const bool     FRESH = t.seen && DT < 0.1, SAME_PATH = FRESH && BEGUN.distance(t.x) < LOOSE;
        if (FRESH && GOAL != t.goal && SPEED > 20 && SAME_PATH)
            t.ours = true;
        else if (t.ours && !SAME_PATH)
            t.ours = false; // someone put it elsewhere
        bool changed = false;
        if (t.ours) {
            const auto X = Motion::step({t.x.x, t.v.x}, GOAL.x, *SPEC, DT), Y = Motion::step({t.x.y, t.v.y}, GOAL.y, *SPEC, DT);
            t.x                 = {X.x, Y.x};
            t.v                 = {X.v, Y.v};
            const Vector2D LEFT = GOAL - t.x;
            const double   D2   = LEFT.x * LEFT.x + LEFT.y * LEFT.y;
            const bool     DONE = D2 < 0.09 && t.v.size() < 6;
            var->m_Value        = DONE ? GOAL : t.x;
            var->m_Begun        = t.x;
            var->m_fSpringValue = DONE ? 1.F : 0.F;
            var->m_fSpringVelocity = DONE || D2 < 1e-6 ? 0.F : float((t.v.x * LEFT.x + t.v.y * LEFT.y) / D2);
            var->springLastStep    = NOW;
            t.ours                 = !DONE;
            changed                = true;
        } else {
            t.x = var->m_Value;
            t.v = (GOAL - BEGUN) * var->m_fSpringVelocity;
        }
        t.goal = GOAL;
        t.at   = NOW;
        t.seen = true;
        return changed;
    }

    inline void windows(const PHLMONITOR& m) {
        std::erase_if(g_windows, [](const auto& e) { return e.first.expired(); });
        for (const auto& w : Desktop::windowState()->windows()) {
            if (!w || !w->mapped() || w->m_monitor != m)
                continue;
            const auto &POS = w->positionAnimation(), &SIZE = w->sizeAnimation();
            const bool  MOVING = POS->isBeingAnimated() || SIZE->isBeingAnimated();
            const auto  IT     = g_windows.find(w);
            if (!MOVING) {
                if (IT != g_windows.end())
                    g_windows.erase(IT);
                continue;
            }
            auto&      t = g_windows[w];
            const bool P = follow(t.pos, POS), S = follow(t.size, SIZE);
            if (P)
                POS->onUpdate();
            if (S)
                SIZE->onUpdate();
            if (P || S)
                g_pHyprRenderer->damageWindow(w, true);
        }
    }

    // ---- Spaces: one strip, one camera -------------------------------------------------------------
    struct SStrip {
        std::map<PHLWORKSPACEREF, int> slots; // place on the strip; the camera at slot 1.3 shows 1 and 2
        PHLWORKSPACEREF                shown;
        double                         c = 0, v = 0;
        Clock::time_point              at;
        bool                           moving  = false;
        uint64_t                       gesture = 0;
    };
    inline std::map<PHLMONITORREF, SStrip> g_strips;

    inline double width(const PHLMONITOR& m) {
        static auto PGAP = CConfigValue<Config::INTEGER>("general:gaps_workspaces");
        return m->m_size.x + *PGAP;
    }
    inline bool slides(const PHLWORKSPACE& ws) {
        const auto STYLE = ws->m_renderOffset->getStyle();
        return STYLE.empty() || STYLE == "slide";
    }

    // fingers on a sliding strip: they take it from where it is
    inline void adopt(const PHLMONITOR& m) {
        const auto G = g_pUnifiedWorkspaceSwipe.get();
        if (!G || !G->isGestureInProgress() || G->m_monitor != m)
            return;
        auto& s = g_strips[m];
        if (s.gesture == G->sessionID())
            return;
        s.gesture        = G->sessionID();
        const auto SHOWN = G->m_workspaceBegin;
        if (!s.moving || !SHOWN || s.shown != SHOWN || !s.slots.contains(SHOWN))
            return;
        static auto  PDIST = CConfigValue<Config::INTEGER>("gestures:workspace_swipe_distance");
        const double SEED  = (s.c - s.slots[SHOWN]) * std::max<double>(*PDIST, 1);
        if (std::abs(SEED) > 0.5)
            G->update(SEED + G->m_delta);
    }

    inline void spaces(const PHLMONITOR& m) {
        const auto A = m->m_activeWorkspace;
        if (!A || !A->m_renderOffset)
            return;
        adopt(m);
        auto&        s   = g_strips[m];
        const auto   NOW = Clock::now();
        const double X = width(m), DT = seconds(NOW - s.at);
        s.at           = NOW;
        const auto G   = g_pUnifiedWorkspaceSwipe.get();

        if (!s.shown || !s.slots.contains(s.shown) || !slides(A)) {
            s = {.slots = {{A, 0}}, .shown = A, .at = NOW, .gesture = s.gesture};
            return;
        }
        const int CUR = s.slots[s.shown];

        if (G && G->isGestureInProgress() && G->m_monitor == m && s.shown == A) {
            const double C = CUR - A->m_renderOffset->value().x / X;
            if (DT > 0 && DT < 0.1) {
                const double K = 1 - std::exp(-DT / 0.03);
                s.v += ((C - s.c) / DT - s.v) * K;
            }
            s.c      = C;
            s.moving = true;
            s.slots  = {{A, CUR}};
            for (const auto& ref : State::Workspace::state()->workspaces())
                if (const auto WS = ref.lock(); WS && WS != A && WS->m_monitor == m && WS->m_forceRendering && WS->type() != Workspace::eWorkspaceType::SPECIAL &&
                    WS->m_renderOffset->value().x != 0)
                    s.slots[WS] = CUR + (WS->m_renderOffset->value().x > 0 ? 1 : -1);
            return;
        }

        const bool STARTS = !s.moving;
        if (s.shown != A) {
            if (!A->m_renderOffset->isBeingAnimated()) { // no slide wanted
                s = {.slots = {{A, 0}}, .shown = A, .at = NOW, .gesture = s.gesture};
                return;
            }
            if (!s.slots.contains(A)) { // comes in next to the one it replaces
                const int AT = CUR + (A->m_renderOffset->m_Begun.x + A->m_renderOffset->value().x > 0 ? 1 : -1);
                for (auto it = s.slots.begin(); it != s.slots.end();) {
                    const auto OLD = it->first.lock();
                    if (it->second != AT && OLD) {
                        ++it;
                        continue;
                    }
                    if (OLD)
                        OLD->m_renderOffset->warp();
                    it = s.slots.erase(it);
                }
                s.slots[A] = AT;
            }
            s.shown  = A;
            s.moving = true;
        }
        if (!s.moving)
            return;

        const auto SPEC = specOf(A->m_renderOffset);
        const int  TO   = s.slots[A];
        if (!SPEC) {
            s.moving = false;
            return;
        }
        // nothing was drawn while the screen stood still: that time is not part of the slide
        const double FRAME = 1.0 / std::max(m->m_refreshRate, 30.F);
        const auto   NEXT  = Motion::step({s.c, s.v}, TO, *SPEC, std::min(DT, STARTS ? FRAME : 0.05));
        s.c             = NEXT.x;
        s.v             = NEXT.v;
        const bool DONE = std::abs(s.c - TO) * X < 0.25 && std::abs(s.v) * X < 5;
        for (const auto& [ref, slot] : s.slots) {
            const auto WS = ref.lock();
            if (!WS || WS->m_monitor != m)
                continue;
            auto& var = WS->m_renderOffset;
            // measured against the slot before the target, so "how far along" never divides by nothing
            var->m_Goal             = Vector2D{(slot - TO) * X, 0.0};
            var->m_Begun            = Vector2D{(slot - TO + 1) * X, 0.0};
            var->m_Value            = DONE ? var->m_Goal : Vector2D{(slot - s.c) * X, 0.0};
            var->m_fSpringValue     = DONE ? 1.F : float(s.c - TO + 1);
            var->m_fSpringVelocity  = DONE ? 0.F : float(s.v);
            var->springLastStep     = NOW;
            var->m_bIsBeingAnimated = true;
            var->connectToActive();
            if (WS != A)
                WS->m_alpha->setValueAndWarp(1.F);
            var->onUpdate();
        }
        g_pHyprRenderer->damageMonitor(m);
        if (DONE) {
            s.moving = false;
            s.v      = 0;
            s.c      = 0;
            s.slots  = {{A, 0}};
        }
    }

    inline void beforeFrame(const PHLMONITOR& m) {
        if (!m)
            return;
        spaces(m);
        windows(m);
    }
    inline void forget() {
        g_windows.clear();
        g_strips.clear();
    }
}
