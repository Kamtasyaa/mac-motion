#pragma once
// The pointer that grows when it is shaken (Shake.hpp says when and how much). Hyprland goes on drawing
// it, in its own place: once per frame it is handed the pointer's picture at the size wanted, from the
// cursor theme, which has it up to 96 px, so it stays sharp. What was there before is kept, and followed
// if it changes meanwhile (the pointer comes over a text field, or a game hides it), and put back.
#include "Access.hpp"
#include "Shake.hpp"
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/output/Monitor.hpp>

// from X11/Xcursor/Xcursor.h, which brings all of Xlib along, and that has a Time of its own
extern "C" {
struct _XcursorImage {
    unsigned  version, size, width, height, xhot, yhot, delay;
    unsigned* pixels;
};
struct _XcursorImages {
    int             nimage;
    _XcursorImage** images;
    char*           name;
};
_XcursorImages* XcursorLibraryLoadImages(const char* library, const char* theme, int size);
void            XcursorImagesDestroy(_XcursorImages* images);
}

namespace Cursor {
    using Clock = std::chrono::steady_clock;
    using Image = Pointer::CPointerManager::SCursorImageData;

    struct SPicture {
        SP<Pointer::Cursor::CCursorBuffer> buffer;
        SP<Render::ITexture>               tex; // kept from the first time Hyprland made it
        Vector2D                           size, hot;
        double                             until = 0; // s into the animation
    };
    struct SSize {
        int                   nominal = 0;
        std::vector<SPicture> frames;
    };
    struct SBefore { // what Hyprland had
        std::vector<Image>              images;
        WP<Desktop::View::CWLSurface>   surface;
        Vector2D                        hotspot;
        std::string                     shape;
        double                          width = 24; // logical
    };

    inline Shake::CShake                             g_shake;
    inline Shake::SConfig                            g_config;
    inline std::map<std::string, std::vector<SSize>> g_shapes; // "theme/shape"
    inline std::optional<SBefore>                    g_before; // set while the big one is up
    inline SPicture*                                 g_shown = nullptr;
    inline Clock::time_point                         g_last;
    inline bool                                      g_running = false, g_queued = false;

    inline double now() {
        static const auto T0 = Clock::now();
        return std::chrono::duration<double>(Clock::now() - T0).count();
    }

    inline const std::vector<SSize>& pictures(const std::string& theme, const std::string& shape) {
        const auto [IT, NEW] = g_shapes.try_emplace(theme + "/" + shape);
        if (!NEW)
            return IT->second;
        for (const int SIZE : {24, 32, 48, 64, 96, 128, 192, 256}) {
            auto* all = XcursorLibraryLoadImages(shape.c_str(), theme.empty() ? nullptr : theme.c_str(), SIZE);
            if (!all)
                break;
            SSize  s;
            double t = 0;
            for (int i = 0; i < all->nimage; i++) {
                const auto* I = all->images[i];
                if (!i)
                    s.nominal = I->size;
                const Vector2D PX{double(I->width), double(I->height)}, HOT{double(I->xhot), double(I->yhot)};
                t += std::max(I->delay, 1u) / 1000.0;
                s.frames.push_back({makeShared<Pointer::Cursor::CCursorBuffer>(reinterpret_cast<const uint8_t*>(I->pixels), PX, HOT), nullptr, PX, HOT, t});
            }
            XcursorImagesDestroy(all);
            if (s.frames.empty() || (!IT->second.empty() && IT->second.back().nominal >= s.nominal))
                break; // the theme has no bigger one
            IT->second.push_back(std::move(s));
        }
        return IT->second;
    }

    // false: there is no pointer to enlarge
    inline bool remember() {
        auto&      P  = *Pointer::mgr();
        const auto& I = P.m_currentCursorImage;
        const auto  S = I.surface.lock();
        if (!S && !I.pBuffer)
            return false;
        SBefore b;
        if (S) { // the app's own picture, size unknown: the arrow stands in for it
            b.surface = I.surface;
            b.shape   = "left_ptr";
        } else {
            b.images = P.m_cursorImages;
            if (b.images.empty())
                b.images.push_back(I);
            b.shape = Pointer::Cursor::mgr()->m_lastCursorName;
        }
        b.hotspot = I.hotspot;
        const auto& THEME = Pointer::Cursor::mgr()->m_theme;
        const auto* SET   = &pictures(THEME, b.shape);
        const bool  KNOWN = !S && !SET->empty();
        if (SET->empty())
            SET = &pictures(THEME, b.shape = "left_ptr");
        if (SET->empty())
            return false;
        const auto& FIRST = SET->front();
        b.width  = KNOWN ? I.logicalSize().x : std::max(Pointer::Cursor::mgr()->m_size, 16) * FIRST.frames[0].size.x / FIRST.nominal;
        g_before = std::move(b);
        g_shown  = nullptr;
        return true;
    }
    inline bool changedByOthers() {
        return !g_shown || Pointer::mgr()->m_currentCursorImage.pBuffer != g_shown->buffer || Pointer::mgr()->m_currentCursorImage.surface;
    }
    inline void putBack() {
        if (g_before && g_shown && !changedByOthers()) {
            const SBefore B = *std::exchange(g_before, std::nullopt);
            if (!B.images.empty())
                Pointer::mgr()->setCursorBuffers(B.images);
            else if (const auto S = B.surface.lock())
                Pointer::mgr()->setCursorSurface(S, B.hotspot);
            else
                g_pInputManager->restoreCursorIconToApp();
        }
        g_before.reset();
        g_shown   = nullptr;
        g_running = false;
    }
    inline void show(double times, double scale) {
        const auto&  SET  = pictures(Pointer::Cursor::mgr()->m_theme, g_before->shape);
        const double W    = g_before->width * times;
        auto*        size = const_cast<SSize*>(&SET.back());
        for (const auto& s : SET)
            if (s.frames[0].size.x >= W * scale - 0.5) {
                size = const_cast<SSize*>(&s);
                break;
            }
        const double T   = std::fmod(now(), size->frames.back().until);
        auto*        pic = &size->frames.back();
        for (auto& f : size->frames)
            if (T < f.until) {
                pic = &f;
                break;
            }
        auto& P = *Pointer::mgr();
        if (g_shown && P.m_currentCursorImage.pBuffer == g_shown->buffer && P.m_currentCursorImage.bufferTex)
            g_shown->tex = P.m_currentCursorImage.bufferTex;
        Image i;
        i.pBuffer   = pic->buffer;
        i.bufferTex = pic->tex;
        i.size      = pic->size;
        i.scale     = pic->size.x / W;
        i.hotspot   = pic->hot / double(i.scale);
        g_shown     = pic;
        P.setCursorBuffers({i});
    }

    inline bool allowed() {
        return g_config.size > 1 && g_pInputManager->m_currentlyHeldButtons.empty() && !g_pInputManager->isConstrained();
    }
    // every movement of the pointer
    inline void moved(const Vector2D& at) {
        if (!allowed()) {
            g_shake.forget();
            return;
        }
        g_shake.move(at.x, at.y, now());
        if (g_shake.strokes() == Shake::START - 1 && !g_running) // read the pictures before they are needed
            pictures(Pointer::Cursor::mgr()->m_theme, Pointer::Cursor::mgr()->m_lastCursorName);
    }
    // just before a frame is drawn
    inline void beforeFrame(const PHLMONITOR& m) {
        if (!g_shake.active() || !m || !m->logicalBox().containsPoint(Pointer::mgr()->position()))
            return;
        const auto   T  = Clock::now();
        const double DT = g_running ? std::clamp(std::chrono::duration<double>(T - g_last).count(), 0.0, 0.05) : 1 / 120.0;
        g_last          = T;
        if (g_pInputManager->isConstrained() || ((!g_before || changedByOthers()) && !remember())) { // a game took it, or hid it
            g_shake.stop();
            putBack();
            return;
        }
        g_running = true;
        if (g_shake.step(now(), DT, g_config))
            show(g_shake.size(), m->m_scale);
        else
            putBack();
    }
    // after it: the next one
    inline void afterFrame(const PHLMONITOR& m) {
        if (!g_running || g_queued || !m)
            return;
        g_queued = true;
        g_pEventLoopManager->doLater([ref = PHLMONITORREF{m}] {
            g_queued = false;
            if (const auto M = ref.lock(); M && g_running) {
                Pointer::mgr()->damageCursor(M);
                M->scheduleFrame();
            }
        });
    }
    inline void forget() {
        g_shake.stop();
        putBack();
        g_shapes.clear();
    }
}
