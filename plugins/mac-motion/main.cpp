// mac-motion: windows pour into the Dock and back (the genie effect), with their live content, title
// bar and shadow, on a spring that can be turned around at any moment.
//
// Hyprland draws windows below the Dock, so a window can't be bent in place and still land on it.
// Instead the window is parked on its hidden workspace straight away, and a live snapshot of it
// (taken again for every frame) is drawn, bent, above everything until it has landed.
//
// The Dock and this plugin hand over by agreement, not by timers:
//   hyprctl macmotion minimize ADDR X Y W WORKSPACE   X Y = centre of the Dock tile, W = its size
//   hyprctl macmotion restore  ADDR X Y W WORKSPACE
//   hyprctl macmotion target   ADDR X Y W             the tile moved (the Dock is making room)
//   hyprctl macmotion release  ADDR                   the tile shows the thumbnail: stop drawing
// (the shell sends the same words through hl.plugin.mac_motion.send)
// events on socket2:  macmotion>>thumb,ADDR,PATH · flying,ADDR · landed,ADDR · restored,ADDR · gone,ADDR
//
// The idea of a window's snapshot poured by a plugin was studied in shlok-shinde/hyprglass
// (BSD-3-Clause, src/Genie.cpp); no code was taken from it.
#include "Cursor.hpp"
#include "Funnel.hpp"
#include "Momentum.hpp"
#include "Spring.hpp"

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/ipc/s2/S2.hpp>
#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/config/shared/animation/AnimationTree.hpp>
#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/pointer/PointerManager.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/Shader.hpp>
#include <hyprland/src/render/decorations/DecorationPositioner.hpp>
#include <hyprland/src/render/gl/GLFramebuffer.hpp>
#include <GLES3/gl32.h>
#include <cairo/cairo.h>
#include <atomic>
#include <charconv>
#include <chrono>
#include <cstdlib>
#include <filesystem>
#include <format>
#include <map>
#include <memory>
#include <sstream>
#include <thread>
extern "C" {
#include <lauxlib.h>
#include <lua.h>
}

using Render::GL::g_pHyprOpenGL;

namespace {
    using Clock = std::chrono::steady_clock;

    constexpr double MARGIN    = 60;   // logical px around the frame that fly along (the shadow)
    constexpr double FIT       = 0.92; // of the tile, as DockTile.qml shows its thumbnail
    constexpr double HOLD_MS   = 400;  // the Dock never answered: stop drawing anyway
    constexpr int    THUMB_MAX = 256;

    HANDLE           PHANDLE = nullptr;

    struct SThumb { // encoded on a thread, announced from the main loop
        std::atomic<bool> done = false;
        std::string       path;
    };

    struct SFlight {
        PHLWINDOWREF             window;
        std::string              address;
        PHLMONITORREF            monitor;
        std::string              home;             // workspace it goes back to
        bool                     minimizing = true;
        bool                     active     = false; // drawn with the look of the focused window
        Motion::SState           p;                // 0 = the window at rest, 1 = in the Dock
        Motion::SState           lead;             // what p is drawn after (Spring.hpp, follow)
        Funnel::SBox             frame, tile;      // global logical px; tile = {centre x, centre y, size}
        SP<Render::IFramebuffer> picture;
        SP<Render::IFramebuffer> shade;            // as it was at the start, with its shadow
        SP<Render::IFramebuffer> behind;           // what is behind it, blurred (translucent windows)
        bool                     glass = false;
        bool                     scale = false;    // Dock setting: Scale instead of Genie
        double                   corner = 0;       // px
        Clock::time_point        last;
        bool                     started = false;  // a frame of it has been on screen
        bool                     landed  = false;
        Clock::time_point        landedAt;
        std::shared_ptr<SThumb>  thumb;
        uint64_t                 frames = 0;
    };

    std::vector<std::unique_ptr<SFlight>> g_flights;
    std::map<std::string, std::string>    g_thumbs; // address → file, while the window is minimised
    std::map<std::string, Motion::SSpec>  g_specs = {{"minimize", {0.75, 0.8}}, {"restore", {0.55, 0.88, 0.5}}};
    double                                g_freeze = -1; // debug: hold every flight at this progress
    bool                                  g_tickQueued = false;
    bool                                  g_alive      = false;
    unsigned                              g_serial     = 0;
    CHyprSignalListener                   g_pre, g_stage, g_closed, g_swipe, g_move;
    SP<IPC::Socket1::SCommand>            g_command;

    bool                                  g_tracing = false; // tests: one line per frame
    std::string                           g_trace;

    void                                  queueTick();

    std::string                           addressOf(const PHLWINDOW& w) {
        return std::format("0x{:x}", reinterpret_cast<uintptr_t>(w.get()));
    }
    void post(const std::string& what) {
        IPC::Socket2::sock()->postEvent({.event = "macmotion", .data = what});
    }
    void dropThumb(const std::string& address) {
        if (const auto IT = g_thumbs.find(address); IT != g_thumbs.end()) {
            std::error_code ec;
            std::filesystem::remove(IT->second, ec);
            g_thumbs.erase(IT);
        }
    }
    void lua(const std::string& call) {
        HyprlandAPI::invokeHyprctlCommand("dispatch", call);
    }
    PHLWINDOW windowBy(std::string_view a) {
        if (a.starts_with("0x"))
            a.remove_prefix(2);
        uintptr_t v = 0;
        if (std::from_chars(a.data(), a.data() + a.size(), v, 16).ec != std::errc{})
            return nullptr;
        for (const auto& w : Desktop::windowState()->windows())
            if (reinterpret_cast<uintptr_t>(w.get()) == v)
                return w;
        return nullptr;
    }
    SFlight* flightOf(const PHLWINDOW& w) {
        for (auto& f : g_flights)
            if (f->window.lock() == w)
                return f.get();
        return nullptr;
    }

    // the window as you see it: surface + title bar + border, without the shadow
    Funnel::SBox frameOf(const PHLWINDOW& w) {
        const auto   MAIN = w->getWindowMainSurfaceBox();
        const auto   RES  = g_pDecorationPositioner->getWindowDecorationReserved(w);
        const double B    = w->presentation().borderSize();
        return {MAIN.x - RES.topLeft.x - B, MAIN.y - RES.topLeft.y - B, MAIN.width + RES.topLeft.x + RES.bottomRight.x + 2 * B,
                MAIN.height + RES.topLeft.y + RES.bottomRight.y + 2 * B};
    }
    // the thumbnail inside the tile
    Funnel::SBox landing(const SFlight& f) {
        const double K = FIT * f.tile.w / std::max(f.frame.w, f.frame.h), W = f.frame.w * K, H = f.frame.h * K;
        return {f.tile.x - W / 2, f.tile.y - H / 2, W, H};
    }
    CBox covered(const SFlight& f) {
        const auto   T  = landing(f);
        const double x1 = std::min(f.frame.x, T.x) - MARGIN, y1 = std::min(f.frame.y, T.y) - MARGIN;
        const double x2 = std::max(f.frame.x + f.frame.w, T.x + T.w) + MARGIN, y2 = std::max(f.frame.y + f.frame.h, T.y + T.h) + MARGIN;
        return {x1, y1, x2 - x1, y2 - y1};
    }

    // a window coming or going between workspaces must not also fade or slide: this is its animation
    void settleWindow(const PHLWINDOW& w) {
        for (int i = 0; i < Desktop::View::WINDOW_ALPHA_LAST; i++)
            if (auto& a = w->presentation().alpha(static_cast<Desktop::View::eWindowAlpha>(i)))
                a->warp();
        w->positionAnimation()->warp();
        w->sizeAnimation()->warp();
    }

    // apps stop drawing while hidden; keep this one going so the picture stays live
    // (what Hyprland does for misc:render_unfocused_fps, once per frame)
    void askForFrame(const PHLWINDOW& w, const PHLMONITOR& m) {
        w->setSuspended(false);
        if (const auto S = w->resource())
            S->breadthfirst(
                [&m](SP<CWLSurfaceResource> s, const Vector2D&, void*) {
                    s->m_stateQueue.unlockFirst(LOCK_REASON_FENCE | LOCK_REASON_FIFO | LOCK_REASON_TIMER);
                    s->presentFeedback(Time::steadyNow(), m, true);
                },
                nullptr);
    }
    void letSleep(const PHLWINDOW& w) {
        w->setSuspended(w->isHidden() || !w->m_workspace || !w->m_workspace->visible());
    }

    // A hidden workspace is transparent and slid aside, and Hyprland takes no picture of it. For the
    // length of one snapshot its presentation is swapped for a plain one (swapped, not set: nothing
    // is animated, damaged or announced).
    struct SShown {
        PHLWORKSPACE         ws;
        PHLANIMVAR<Vector2D> offset;
        PHLANIMVAR<float>    alpha;
        bool                 forced = false;
        SShown(PHLWORKSPACE w) : ws(w) {
            if (!ws)
                return;
            Animation::mgr()->createAnimation(Vector2D{}, offset, Config::animationTree()->getAnimationPropertyConfig("global"), AVARDAMAGE_NONE);
            Animation::mgr()->createAnimation(1.F, alpha, Config::animationTree()->getAnimationPropertyConfig("global"), AVARDAMAGE_NONE);
            swap();
            forced               = ws->m_forceRendering;
            ws->m_forceRendering = true;
        }
        ~SShown() {
            if (!ws)
                return;
            ws->m_forceRendering = forced;
            swap();
        }
        SShown(const SShown&) = delete;
        void swap() {
            std::swap(ws->m_renderOffset, offset);
            std::swap(ws->m_alpha, alpha);
        }
    };
    // Hyprland's snapshot buffer has no stencil, so what is cut out with one (the title bar under the
    // window) is not cut out. Called when the window is about to be drawn into it.
    struct {
        GLuint rb = 0;
        int    w = 0, h = 0;
        bool   wanted = false;
    } g_stencil;
    void lendStencil(Render::CRenderContext& ctx) {
        const auto FB = dynamic_cast<Render::GL::CGLFramebuffer*>(ctx.m_data.currentFB.get());
        if (!FB)
            return;
        const int W = FB->m_size.x, H = FB->m_size.y;
        if (!g_stencil.rb)
            glGenRenderbuffers(1, &g_stencil.rb);
        glBindRenderbuffer(GL_RENDERBUFFER, g_stencil.rb);
        if (g_stencil.w != W || g_stencil.h != H) {
            glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8, W, H);
            g_stencil.w = W;
            g_stencil.h = H;
        }
        Render::GL::CFramebufferBindingGuard guard(g_pHyprOpenGL);
        g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, FB->getFBID());
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_STENCIL_ATTACHMENT, GL_RENDERBUFFER, g_stencil.rb);
        glBindRenderbuffer(GL_RENDERBUFFER, 0);
    }

    // The live picture has no shadow and no blur in it: in a snapshot there is nothing behind the
    // window, so a translucent title bar would come out over its own shadow, or over blurred black.
    // Both are added when the picture is drawn; the shadow comes from one extra picture (shade).
    // The window has no focus while it is parked, and its title bar's buttons would go grey for the
    // flight and flash into colour on arrival. For the picture only, it is the focused one.
    struct SFocused {
        PHLWINDOWREF before;
        bool         on = false;
        SFocused(const PHLWINDOW& w, bool wanted) : on(wanted) {
            if (on)
                before = std::exchange(Desktop::focusState()->m_focusWindow, PHLWINDOWREF{w});
        }
        ~SFocused() {
            if (on)
                Desktop::focusState()->m_focusWindow = before;
        }
        SFocused(const SFocused&) = delete;
    };
    bool takePicture(SFlight& f, const PHLWINDOW& w) {
        SShown                     shown(w->m_workspace);
        SFocused                   focused(w, f.active);
        CConfigValue<Config::BOOL> blur("decoration:blur:enabled"), shadow("decoration:shadow:enabled");
        const bool                 BLUR = *blur, SHADOW = *shadow;
        const auto                 take = [&w] {
            g_stencil.wanted = true;
            auto fb          = g_pHyprRenderer->makeSnapshotFB(w);
            g_stencil.wanted = false;
            return fb && fb->getTexture() ? fb : nullptr;
        };
        f.glass     = w->shouldBlur();
        *blur.ptr() = false;
        if (!f.shade)
            f.shade = take();
        *shadow.ptr() = false;
        const auto FB = take();
        *shadow.ptr() = SHADOW;
        *blur.ptr()   = BLUR;
        if (!FB || !f.shade)
            return false;
        f.picture = FB;
        return true;
    }

    // ---- drawing -----------------------------------------------------------------------------
    const char* VERT = R"(#version 320 es
layout(location = 0) in vec2 pos;      // monitor px
layout(location = 1) in vec3 row;      // left edge, right edge, v
uniform mat3 proj;
uniform vec2 screen;
out vec3 vRow;
out float vX;
void main() {
    vRow = row;
    vX = pos.x;
    gl_Position = vec4((proj * vec3(pos / screen, 1.0)).xy, 0.0, 1.0);
}
)";
    const char* FRAG = R"(#version 320 es
precision highp float;
in vec3 vRow;
in float vX;
uniform sampler2D tex;
uniform sampler2D shade;               // the shadow, outside the window's shape
uniform vec4 frame;                    // the window in the picture, px
uniform vec2 texSize;
uniform float outside;                 // how much of the shadow is still there
uniform float opacity;
uniform sampler2D behind;              // the blurred desktop, for translucent windows
uniform float glass;                   // how much of it shows
uniform float corner;                  // the window's rounding, px in the picture
layout(location = 0) out vec4 color;
float edge(vec2 at) {                  // px outside the window's rounded shape, negative inside
    vec2 q = abs(at - frame.xy - frame.zw * 0.5) - frame.zw * 0.5 + corner;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
}
void main() {
    float u = (vX - vRow.x) / max(vRow.y - vRow.x, 1e-3);
    vec2 src = frame.xy + vec2(u, vRow.z) * frame.zw;
    // shrinking up to 25x: average the pixels that fall into this one instead of picking a few
    vec2 step = vec2(frame.z / max(vRow.y - vRow.x, 1e-3), abs(dFdy(src.y)));
    ivec2 n = ivec2(clamp(ceil(step * 0.5), vec2(1.0), vec2(14.0)));
    vec4 sum = vec4(0.0);
    for (int j = 0; j < n.y; j++)
        for (int i = 0; i < n.x; i++) {
            vec2 at = src + ((vec2(float(i), float(j)) + 0.5) / vec2(n) - 0.5) * step;
            vec4 c = textureLod(tex, at / texSize, 0.0);
            float d = edge(at);
            if (d > -1.0)
                c = mix(c, textureLod(shade, at / texSize, 0.0) * outside, clamp(d + 0.5, 0.0, 1.0));
            if (any(lessThan(at, vec2(0.0))) || any(greaterThan(at, texSize)))
                continue;                  // off screen: there is no shadow to show
            sum += c;
        }
    color = sum / float(n.x * n.y);
    if (glass > 0.0) {
        float inside = clamp(0.5 - edge(src) / max(max(step.x, step.y), 1.0), 0.0, 1.0);
        vec3 b = texture(behind, gl_FragCoord.xy / vec2(textureSize(behind, 0))).rgb;
        color += vec4(b, 1.0) * (1.0 - color.a) * inside * glass;
    }
    color *= opacity;
}
)";
    struct SGl {
        SP<CShader> shader;
        GLuint      vao = 0, vbo = 0;
        GLint       proj = -1, screen = -1, tex = -1, frame = -1, texSize = -1, outside = -1, opacity = -1, behind = -1, shade = -1, glass = -1, corner = -1;
        bool        failed = false;
    } g_gl;

    bool glReady() {
        if (g_gl.shader)
            return true;
        if (g_gl.failed)
            return false;
        auto s = makeShared<CShader>();
        if (!s->createProgram(VERT, FRAG, true, false)) {
            g_gl.failed = true;
            return false;
        }
        const GLuint P = s->program();
        g_gl.proj      = glGetUniformLocation(P, "proj");
        g_gl.screen    = glGetUniformLocation(P, "screen");
        g_gl.tex       = glGetUniformLocation(P, "tex");
        g_gl.frame     = glGetUniformLocation(P, "frame");
        g_gl.texSize   = glGetUniformLocation(P, "texSize");
        g_gl.outside   = glGetUniformLocation(P, "outside");
        g_gl.opacity   = glGetUniformLocation(P, "opacity");
        g_gl.behind    = glGetUniformLocation(P, "behind");
        g_gl.shade     = glGetUniformLocation(P, "shade");
        g_gl.glass     = glGetUniformLocation(P, "glass");
        g_gl.corner    = glGetUniformLocation(P, "corner");
        glGenVertexArrays(1, &g_gl.vao);
        glGenBuffers(1, &g_gl.vbo);
        glBindVertexArray(g_gl.vao);
        g_pHyprOpenGL->bindArrayBuffer(g_gl.vbo);
        glEnableVertexAttribArray(0);
        glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 5 * sizeof(float), nullptr);
        glEnableVertexAttribArray(1);
        glVertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, 5 * sizeof(float), reinterpret_cast<void*>(2 * sizeof(float)));
        glBindVertexArray(0);
        g_pHyprOpenGL->bindArrayBuffer(0);
        g_gl.shader = s;
        return true;
    }

    // rows → one triangle strip, the shadow's margin included on all four sides
    std::vector<float> strip(const std::vector<Funnel::SRow>& rows, const Funnel::SBox& frame, double margin) {
        std::vector<float> v;
        const auto         add = [&](double y, double left, double right, double t) {
            const double M = margin * (right - left) / frame.w;
            for (const double X : {left - M, right + M})
                for (const double F : {X, y, left, right, t})
                    v.push_back(static_cast<float>(F));
        };
        const auto &A = rows.front(), &Z = rows.back();
        if (margin > 0)
            add(A.y - margin * (A.right - A.left) / frame.w, A.left, A.right, -margin / frame.h);
        for (const auto& R : rows)
            add(R.y, R.left, R.right, R.v);
        if (margin > 0)
            add(Z.y + margin * (Z.right - Z.left) / frame.w, Z.left, Z.right, 1 + margin / frame.h);
        return v;
    }

    void drawStrip(const std::vector<float>& v, const SP<Render::ITexture>& tex, const SP<Render::ITexture>& shade, const std::array<float, 9>& proj, const Vector2D& screen, const Funnel::SBox& framePx,
                   float outside, float opacity = 1, float glass = 0, float corner = 0) {
        g_pHyprOpenGL->useShader(g_gl.shader);
        glUniformMatrix3fv(g_gl.proj, 1, GL_TRUE, proj.data());
        glUniform2f(g_gl.screen, screen.x, screen.y);
        glUniform1i(g_gl.tex, 0);
        glUniform4f(g_gl.frame, framePx.x, framePx.y, framePx.w, framePx.h);
        glUniform2f(g_gl.texSize, tex->m_size.x, tex->m_size.y);
        glUniform1f(g_gl.outside, outside);
        glUniform1f(g_gl.opacity, opacity);
        glUniform1i(g_gl.behind, 1);
        glUniform1i(g_gl.shade, 2);
        glUniform1f(g_gl.glass, glass);
        glUniform1f(g_gl.corner, corner);
        g_pHyprOpenGL->setActiveTexture(GL_TEXTURE2);
        shade->bind();
        g_pHyprOpenGL->setActiveTexture(GL_TEXTURE0);
        tex->bind();
        glBindVertexArray(g_gl.vao);
        g_pHyprOpenGL->bindArrayBuffer(g_gl.vbo);
        glBufferData(GL_ARRAY_BUFFER, v.size() * sizeof(float), v.data(), GL_STREAM_DRAW);
    }

    Funnel::SBox toPx(const Funnel::SBox& b, const PHLMONITOR& m) {
        const double S = m->m_scale;
        return {(b.x - m->m_position.x) * S, (b.y - m->m_position.y) * S, b.w * S, b.h * S};
    }

    double smooth(double a, double b, double x) {
        const double T = std::clamp((x - a) / (b - a), 0.0, 1.0);
        return T * T * (3 - 2 * T);
    }
    double progress(const SFlight& f) {
        return g_freeze >= 0 ? g_freeze : std::clamp(f.p.x, 0.0, 1.0);
    }

    // the blurred desktop behind a translucent window; Hyprland's blur buffer is reused by the
    // next layer, so it is copied
    void keepBehind(Render::CRenderContext& ctx, SFlight& f) {
        const auto BLUR = g_pHyprRenderer->blurMainFramebuffer(ctx, 1.F, ctx.m_data.damage, {.owner = f.window});
        if (!BLUR || !BLUR->getTexture())
            return;
        const auto SIZE = BLUR->m_size;
        if (!f.behind)
            f.behind = g_pHyprRenderer->createFB("mac-motion behind");
        if (!f.behind || !f.behind->alloc(SIZE.x, SIZE.y, BLUR->m_drmFormat))
            return;
        const auto                          FROM = dynamic_cast<Render::GL::CGLFramebuffer*>(BLUR.get()), TO = dynamic_cast<Render::GL::CGLFramebuffer*>(f.behind.get());
        Render::GL::CFramebufferBindingGuard guard(g_pHyprOpenGL);
        g_pHyprOpenGL->disableScissor();
        g_pHyprOpenGL->bindFramebuffer(GL_READ_FRAMEBUFFER, FROM->getFBID());
        g_pHyprOpenGL->bindFramebuffer(GL_DRAW_FRAMEBUFFER, TO->getFBID());
        glBlitFramebuffer(0, 0, SIZE.x, SIZE.y, 0, 0, SIZE.x, SIZE.y, GL_COLOR_BUFFER_BIT, GL_NEAREST);
    }

    // Twice per frame: among the windows, below the menu bar and the Dock, where it is at rest; and
    // above everything, where it has to be when it lands. The second one fades in over the first.
    void drawFlight(Render::CRenderContext& ctx, SFlight& f, bool over) {
        const auto MON = ctx.m_data.pMonitor.lock();
        if (!MON || !f.picture || !f.picture->getTexture() || !glReady())
            return;
        const double P = progress(f), OVER = smooth(0, 0.3, P);
        if (!over && f.glass)
            keepBehind(ctx, f);
        if (over ? OVER <= 0 : OVER >= 1)
            return;
        const float GLASS = f.glass && f.behind && f.behind->getTexture() ? 1 - smooth(0.7, 1, P) : 0;
        const auto  FRAME = toPx(f.frame, MON), TO = toPx(landing(f), MON);
        const auto  V    = strip(f.scale ? Funnel::shrink(FRAME, TO, P) : Funnel::rows(FRAME, TO, P), FRAME, MARGIN * MON->m_scale);
        const auto  SIZE = MON->m_transformedSize;
        const auto  PROJ = g_pHyprRenderer->projectBoxToTarget(ctx, CBox{0, 0, SIZE.x, SIZE.y}).getMatrix();

        g_pHyprRenderer->blend(true);
        if (GLASS > 0) {
            g_pHyprOpenGL->setActiveTexture(GL_TEXTURE1);
            f.behind->getTexture()->bind();
        }
        const double SHADOW = std::pow(1 - P, 2) * (over ? 1 : 1 - OVER);
        drawStrip(V, f.picture->getTexture(), f.shade->getTexture(), PROJ, SIZE, FRAME, SHADOW, over ? OVER : 1, GLASS, f.corner);
        ctx.m_data.damage.forEachRect([&](const auto& r) {
            g_pHyprOpenGL->scissor(ctx, &r);
            glDrawArrays(GL_TRIANGLE_STRIP, 0, V.size() / 5);
        });
        g_pHyprOpenGL->scissor(ctx, nullptr);
        glBindVertexArray(0);
        g_pHyprOpenGL->bindArrayBuffer(0);
    }

    class CFlightElement : public IPassElement {
      public:
        CFlightElement(PHLWINDOWREF w, bool over) : m_w(w), m_over(over) {}
        std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
            if (auto* f = flightOf(m_w.lock())) {
                drawFlight(ctx, *f, m_over);
                if (m_over) {
                    f->started = true;
                    f->frames++;
                }
            }
            return {};
        }
        bool needsLiveBlur(Render::CRenderContext&) override {
            const auto* f = flightOf(m_w.lock());
            return !m_over && f && f->glass;
        }
        bool needsPrecomputeBlur(Render::CRenderContext&) override {
            return false;
        }
        const char* passName() override {
            return "CMacMotionFlight";
        }
        ePassElementType type() override {
            return EK_CUSTOM;
        }
        bool undiscardable(Render::CRenderContext&) override {
            return true;
        }
        std::optional<CBox> boundingBox(Render::CRenderContext& ctx) override {
            const auto  MON = ctx.m_data.pMonitor.lock();
            const auto* f   = flightOf(m_w.lock());
            if (!MON || !f)
                return CBox{};
            return covered(*f).translate(-MON->m_position);
        }

      private:
        PHLWINDOWREF m_w;
        bool         m_over;
    };

#ifdef MM_TEST
    // every composited frame of a region, exactly as it goes to the screen: tests/film.py
    struct {
        bool                      on = false;
        int                       x = 0, y = 0, w = 0, h = 0;
        std::vector<std::vector<uint8_t>> frames;
        std::vector<double>       times;
    } g_film;
    // read from the buffer the screen is given: Hyprland's own working picture is only right where
    // something changed
    void filmFrame(const PHLMONITOR& m) {
        const auto BUF = m->m_output->state->state().buffer;
        const auto RB  = BUF ? g_pHyprRenderer->getOrCreateRenderbuffer(BUF, m->m_output->state->state().drmFormat) : nullptr;
        if (!RB || !RB->good() || !RB->getFB())
            return;
        GLint before = 0;
        glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING, &before);
        glBindFramebuffer(GL_READ_FRAMEBUFFER, dc<Render::GL::CGLFramebuffer*>(RB->getFB().get())->getFBID());
        std::vector<uint8_t> px(size_t(g_film.w) * g_film.h * 4);
        glPixelStorei(GL_PACK_ALIGNMENT, 4);
        glReadPixels(g_film.x, g_film.y, g_film.w, g_film.h, GL_RGBA, GL_UNSIGNED_BYTE, px.data());
        glBindFramebuffer(GL_READ_FRAMEBUFFER, before);
        g_film.frames.push_back(std::move(px));
        g_film.times.push_back(std::chrono::duration<double, std::milli>(Clock::now().time_since_epoch()).count());
    }
#endif

    // ---- the Dock's thumbnail ------------------------------------------------------------------
    // drawn from the same picture with the same averaging, so tile and landing look the same
    void makeThumb(SFlight& f) {
        const auto MON = f.monitor.lock();
        if (!MON || !f.picture || !glReady())
            return;
        const double K = THUMB_MAX / std::max(f.frame.w, f.frame.h);
        const int    W = std::max(1, static_cast<int>(std::round(f.frame.w * K))), H = std::max(1, static_cast<int>(std::round(f.frame.h * K)));

        g_pHyprOpenGL->makeEGLCurrent();
        GLint oldFb = 0, oldVp[4];
        glGetIntegerv(GL_FRAMEBUFFER_BINDING, &oldFb);
        glGetIntegerv(GL_VIEWPORT, oldVp);
        auto fb = g_pHyprRenderer->createFB("mac-motion thumb");
        if (!fb || !fb->alloc(W, H))
            return;
        const auto GLFB = dynamic_cast<Render::GL::CGLFramebuffer*>(fb.get());
        g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, GLFB->getFBID());
        g_pHyprOpenGL->setViewport(0, 0, W, H);
        g_pHyprOpenGL->disableScissor();
        glClearColor(0, 0, 0, 0);
        glClear(GL_COLOR_BUFFER_BIT);
        const Funnel::SBox              ALL{0, 0, double(W), double(H)};
        const std::vector<Funnel::SRow> ROWS = {{0, 0, double(W), 0}, {double(H), 0, double(W), 1}};
        const auto                      V    = strip(ROWS, ALL, 0);
        g_pHyprRenderer->blend(false);
        drawStrip(V, f.picture->getTexture(), f.shade->getTexture(), {2, 0, -1, 0, 2, -1, 0, 0, 1}, {double(W), double(H)}, toPx(f.frame, MON), 0, 1, 0, f.corner);
        glDrawArrays(GL_TRIANGLE_STRIP, 0, V.size() / 5);
        glBindVertexArray(0);
        g_pHyprOpenGL->bindArrayBuffer(0);
        auto px = std::make_shared<std::vector<uint8_t>>(size_t(W) * H * 4);
        glPixelStorei(GL_PACK_ALIGNMENT, 4);
        glReadPixels(0, 0, W, H, GL_RGBA, GL_UNSIGNED_BYTE, px->data());
        g_pHyprRenderer->blend(true);
        g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, oldFb);
        g_pHyprOpenGL->setViewport(oldVp[0], oldVp[1], oldVp[2], oldVp[3]);

        const char* RT = getenv("XDG_RUNTIME_DIR");
        f.thumb        = std::make_shared<SThumb>();
        f.thumb->path  = std::format("{}/mac-motion/{}-{}.png", RT ? RT : "/tmp", f.address, ++g_serial);
        std::thread([thumb = f.thumb, px, W, H] {
            std::error_code ec;
            std::filesystem::create_directories(std::filesystem::path(thumb->path).parent_path(), ec);
            auto* s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, W, H);
            cairo_surface_flush(s);
            for (int y = 0; y < H; y++) {
                auto* row = reinterpret_cast<uint32_t*>(cairo_image_surface_get_data(s) + size_t(y) * cairo_image_surface_get_stride(s));
                for (int x = 0; x < W; x++) {
                    const uint8_t* c = px->data() + (size_t(y) * W + x) * 4;
                    row[x]           = uint32_t(c[3]) << 24 | uint32_t(c[0]) << 16 | uint32_t(c[1]) << 8 | c[2];
                }
            }
            cairo_surface_mark_dirty(s);
            const bool OK = cairo_surface_write_to_png(s, thumb->path.c_str()) == CAIRO_STATUS_SUCCESS;
            cairo_surface_destroy(s);
            if (!OK)
                thumb->path.clear();
            thumb->done = true;
        }).detach();
    }

    bool g_withoutMomentum = false; // only ever set by a test
#ifdef MM_TEST
    // one line per frame: offsets of the Spaces, place and size of the windows
    bool        g_watching = false;
    std::string g_watched;
    void        watchFrame(const PHLMONITOR& m) {
        if (!g_watching)
            return;
        g_watched += std::format("{:.3f}", std::chrono::duration<double, std::milli>(Clock::now().time_since_epoch()).count());
        for (const auto& ref : State::Workspace::state()->workspaces())
            if (const auto WS = ref.lock(); WS && WS->m_monitor == m && WS->type() != Workspace::eWorkspaceType::SPECIAL)
                g_watched += std::format(" s{}={:.2f}{}", WS->addressableName(), WS->m_renderOffset->value().x, WS->m_renderOffset->isBeingAnimated() ? "*" : "");
        for (const auto& w : Desktop::windowState()->windows())
            if (w->mapped()) {
                const auto P = w->positionAnimation()->value(), S = w->sizeAnimation()->value();
                g_watched += std::format(" {}={:.2f},{:.2f},{:.2f},{:.2f},{:.3f}", addressOf(w), P.x, P.y, S.x, S.y, w->presentation().alphaValue(Desktop::View::WINDOW_ALPHA_FADE));
            }
        g_watched += "\n";
    }
#endif

    // ---- life of a flight ------------------------------------------------------------------------
    void park(const PHLWINDOW& w, const std::string& ws) {
        lua(std::format("hl.dsp.window.move({{ workspace = \"{}\", window = \"address:{}\", follow = false }})", ws, addressOf(w)));
        settleWindow(w);
    }
    void comeHome(const PHLWINDOW& w, const std::string& ws) {
        const auto A = addressOf(w);
        lua(std::format("hl.dsp.window.move({{ workspace = \"{}\", window = \"address:{}\", follow = false }})", ws, A));
        lua(std::format("hl.dsp.focus({{ window = \"address:{}\" }})", A));
        lua("hl.dsp.window.bring_to_top()");
        settleWindow(w);
    }

    // between frames: end what is over, take the next picture, ask for the next frame
    void tick() {
        for (size_t i = 0; i < g_flights.size();) {
            auto&      f   = *g_flights[i];
            const auto W   = f.window.lock();
            const auto MON = f.monitor.lock();
            const auto BOX = covered(f);
            bool       over = false;
            if (!W || !MON || !W->mapped()) {
                post("gone," + f.address);
                over = true;
            } else if (W->m_workspace && W->m_workspace->visible()) { // someone else brought it back
                post("restored," + f.address);
                over = true;
            } else if (g_freeze < 0 && !f.minimizing && f.p.x <= 0) {
                comeHome(W, f.home);
                post("restored," + f.address);
                dropThumb(f.address);
                over = true;
            } else if (f.landed && std::chrono::duration<double, std::milli>(Clock::now() - f.landedAt).count() > HOLD_MS)
                over = true;
            if (over) {
                if (W && W->mapped())
                    letSleep(W);
                g_flights.erase(g_flights.begin() + i);
                g_pHyprRenderer->damageBox(BOX);
                continue;
            }
            if (f.thumb && f.thumb->done) {
                dropThumb(f.address);
                if (!f.thumb->path.empty()) {
                    g_thumbs[f.address] = f.thumb->path;
                    post(std::format("thumb,{},{}", f.address, f.thumb->path));
                }
                f.thumb.reset();
            }
            if (!f.landed) {
                askForFrame(W, MON);
                takePicture(f, W);
            }
            g_pHyprRenderer->damageBox(BOX);
            i++;
        }
    }
    void queueTick() {
        if (g_tickQueued || g_flights.empty())
            return;
        g_tickQueued = true;
        g_pEventLoopManager->doLater([] {
            g_tickQueued = false;
            if (g_alive)
                tick();
        });
    }

    void onPre(const PHLMONITOR& m) {
        const auto NOW = Clock::now();
        for (auto& f : g_flights) {
            if (f->monitor.lock() != m || f->landed || g_freeze >= 0)
                continue;
            // nothing moves before the first frame is up; a stall doesn't swallow the motion
            const double DT = f->started ? std::clamp(std::chrono::duration<double>(NOW - f->last).count(), 0.0, 0.05) : 0;
            f->last         = NOW;
            const double TO = f->minimizing ? 1 : 0;
            f->p            = Motion::follow(f->p, f->lead, TO, g_specs[f->minimizing ? "minimize" : "restore"], DT);
            if (f->minimizing && f->p.x >= 0.998) { // it hits the Dock with speed left; the tile takes over
                f->p        = {1, 0};
                f->landed   = true;
                f->landedAt = NOW;
                post("landed," + f->address);
            } else if (!f->minimizing && f->p.x <= (f->scale ? 0.0015 : 0.01)) // the funnel is within half a pixel here
                f->p = {0, 0};
            if (g_tracing)
                g_trace += std::format("{:.3f} {} {:.5f} {:.4f}\n", std::chrono::duration<double, std::milli>(NOW.time_since_epoch()).count(), f->address, f->p.x, f->p.v);
        }
    }

    void onStage(const Event::SRenderStageEvent& e) {
        if (e.stage == RENDER_POST)
            Cursor::afterFrame(e.monitor);
#ifdef MM_TEST
        if (g_film.on && e.stage == RENDER_POST && e.monitor)
            filmFrame(e.monitor);
#endif
        if (g_stencil.wanted && e.stage == RENDER_PRE_WINDOW && e.context) {
            g_stencil.wanted = false;
            lendStencil(e.context->get());
            return;
        }
        if (g_flights.empty())
            return;
        if ((e.stage == RENDER_POST_WINDOWS || e.stage == RENDER_LAST_MOMENT) && e.context && e.monitor) {
            auto& ctx = e.context->get();
            for (auto& f : g_flights)
                if (f->monitor.lock() == e.monitor)
                    g_pHyprRenderer->addPassElement(ctx, makeUnique<CFlightElement>(f->window, e.stage == RENDER_LAST_MOMENT));
        } else if (e.stage == RENDER_POST) {
            const bool FIRST = std::ranges::any_of(g_flights, [](const auto& f) { return f->frames == 1; });
            if (FIRST)
                for (auto& f : g_flights)
                    if (f->frames == 1)
                        post("flying," + f->address);
            queueTick();
        }
    }

    std::string fly(std::istringstream& in, bool minimizing) {
        std::string  addr, ws;
        Funnel::SBox tile;
        if (!(in >> addr >> tile.x >> tile.y >> tile.w) || tile.w <= 0)
            return "usage: minimize|restore ADDR X Y W WORKSPACE";
        std::string style;
        in >> ws >> style;
        const auto W = windowBy(addr);
        if (!W || !W->mapped())
            return "no such window";
        if (auto* f = flightOf(W)) { // already on its way: turn around, position and speed as they are
            if (f->minimizing != minimizing)
                f->lead = f->p;
            f->active |= !minimizing;
            f->minimizing = minimizing;
            f->tile       = tile;
            f->landed     = false;
            f->last       = Clock::now();
            if (!minimizing && !ws.empty())
                f->home = ws;
            queueTick();
            return "ok";
        }
        const auto MON = W->m_monitor.lock();
        if (!MON || ws.empty())
            return "no monitor or workspace";
        auto f        = std::make_unique<SFlight>();
        f->window     = W;
        f->address    = addressOf(W);
        f->monitor    = MON;
        f->minimizing = minimizing;
        f->active     = !minimizing || Desktop::focusState()->window() == W; // it gets the focus on arrival
        f->tile       = tile;
        f->p          = {minimizing ? 0.0 : 1.0, 0};
        f->lead       = f->p;
        f->last       = Clock::now();
        f->frame      = frameOf(W);
        f->scale      = style == "scale";
        f->corner     = W->presentation().rounding() * MON->m_scale;
        if (!takePicture(*f, W) || f->frame.w < 1 || f->frame.h < 1)
            return "no picture";
        if (minimizing) {
            f->home = W->m_workspace ? W->m_workspace->addressableName() : "";
            makeThumb(*f);
        } else
            f->home = ws;
        const auto BOX = covered(*f);
        g_flights.push_back(std::move(f));
        if (minimizing)
            park(W, ws);
        g_pHyprRenderer->damageBox(BOX);
        return "ok";
    }

    std::string command(const std::string& line) {
        std::istringstream in{line};
        std::string        verb;
        in >> verb >> verb; // "macmotion", then what
        if (verb == "minimize" || verb == "restore")
            return fly(in, verb == "minimize");
        if (verb == "target") {
            std::string  addr;
            Funnel::SBox t;
            if (!(in >> addr >> t.x >> t.y >> t.w) || t.w <= 0)
                return "usage: target ADDR X Y W";
            if (auto* f = flightOf(windowBy(addr))) {
                g_pHyprRenderer->damageBox(covered(*f));
                f->tile = t;
                g_pHyprRenderer->damageBox(covered(*f));
                return "ok";
            }
            return "not flying";
        }
        if (verb == "release") {
            std::string addr;
            in >> addr;
            if (auto* f = flightOf(windowBy(addr)); f && f->landed) {
                f->landedAt = {}; // the next tick lets go
                g_pHyprRenderer->damageBox(covered(*f));
                queueTick();
                return "ok";
            }
            return "not landed";
        }
        if (verb == "freeze") { // tests
            double p = -1;
            in >> p;
            g_freeze = p;
            queueTick();
            return "ok";
        }
        if (verb == "trace") { // tests: starts over, returns what there was
            g_tracing = true;
            return std::exchange(g_trace, "") + "ok";
        }
#ifdef MM_TEST
        if (verb == "watch") { // starts over, returns what there was
            g_watching = true;
            return std::exchange(g_watched, "") + "ok";
        }
        if (verb == "momentum") {
            std::string how;
            in >> how;
            g_withoutMomentum = how == "off";
            Momentum::forget();
            return "ok";
        }
        if (verb == "hand") { // hand X Y [down|up]: the pointer, moved in the layout, with its left button
            double      x = 0, y = 0;
            std::string how;
            in >> x >> y >> how;
            const uint32_t T = std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now().time_since_epoch()).count();
            Pointer::mgr()->warpTo(Vector2D{x, y});
            g_pInputManager->simulateMouseMovement();
            if (!how.empty())
                g_pInputManager->onMouseButton({.timeMs = T, .button = 272, .state = how == "down" ? WL_POINTER_BUTTON_STATE_PRESSED : WL_POINTER_BUTTON_STATE_RELEASED}, nullptr);
            g_pSeatManager->sendPointerFrame();
            return "ok";
        }
        if (verb == "scroll") { // scroll DX: two fingers sideways on a trackpad; 0 = lifted
            double dx = 0;
            in >> dx;
            const uint32_t T = std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now().time_since_epoch()).count();
            g_pInputManager->onMouseWheel({.timeMs = T, .source = WL_POINTER_AXIS_SOURCE_FINGER, .axis = WL_POINTER_AXIS_HORIZONTAL_SCROLL, .delta = dx});
            g_pSeatManager->sendPointerFrame();
            return "ok";
        }
        if (verb == "swipe") { // swipe begin FINGERS · swipe update DX [DY] · swipe end, as from a trackpad
            std::string what;
            double      x = 3, y = 0;
            in >> what >> x >> y;
            const uint32_t T = std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now().time_since_epoch()).count();
            static uint32_t fingers = 3;
            if (what == "begin")
                g_pInputManager->onSwipeBegin({.timeMs = T, .fingers = fingers = uint32_t(x)});
            else if (what == "update")
                g_pInputManager->onSwipeUpdate({.timeMs = T, .fingers = fingers, .delta = Vector2D{x, y}});
            else
                g_pInputManager->onSwipeEnd({.timeMs = T});
            return "ok";
        }
        if (verb == "film") { // film X Y W H (px) … film stop FILE: raw RGBA frames, FILE.times
            std::string a;
            in >> a;
            if (a != "stop") {
                g_film   = {.on = true, .x = atoi(a.c_str())};
                in >> g_film.y >> g_film.w >> g_film.h;
                return "ok";
            }
            in >> a;
            FILE *f = fopen(a.c_str(), "wb"), *t = fopen((a + ".times").c_str(), "w");
            for (size_t i = 0; f && t && i < g_film.frames.size(); i++) {
                fwrite(g_film.frames[i].data(), 1, g_film.frames[i].size(), f);
                fprintf(t, "%.3f\n", g_film.times[i]);
            }
            if (f) fclose(f);
            if (t) fclose(t);
            const auto N = g_film.frames.size();
            g_film       = {};
            return std::to_string(N);
        }
#endif
        if (verb == "state") {
            std::string out;
            for (const auto& f : g_flights)
                out += std::format("{} {} p={:.4f} v={:.4f} frames={}{}\n", f->address, f->minimizing ? "minimizing" : "restoring", f->p.x, f->p.v, f->frames, f->landed ? " landed" : "");
            return out.empty() ? "idle" : out;
        }
        if (verb == "ping")
            return "mac-motion 1";
        return "usage: macmotion minimize|restore|target|release|state|ping";
    }

    // hyprctl dispatch 'hl.plugin.mac_motion.send("minimize ADDR …")': the shell's way in, over the
    // channel it has open anyway. Answers come as events: pong · thumb · failed,ADDR,why
    int luaSend(lua_State* L) {
        g_pEventLoopManager->doLater([what = std::string{luaL_checkstring(L, 1)}] {
            if (!g_alive)
                return;
            if (what == "hello") {
                post("pong");
                for (const auto& [address, path] : g_thumbs) // the shell came up after them
                    post(std::format("thumb,{},{}", address, path));
                return;
            }
            const auto SAID = command("macmotion " + what);
            if (SAID != "ok" && (what.starts_with("minimize") || what.starts_with("restore"))) {
                std::istringstream in{what};
                std::string        verb, addr;
                in >> verb >> addr;
                post(std::format("failed,{},{}", addr, SAID));
            }
        });
        lua_getglobal(L, "hl"); // dispatch wants a dispatcher back: one that does nothing
        lua_getfield(L, -1, "dsp");
        lua_getfield(L, -1, "no_op");
        lua_call(L, 0, 1);
        return 1;
    }

    // hl.plugin.mac_motion.spec("minimize", response, damping[, ramp]): from motion.json, by hypr/mac-motion.lua
    int luaSpec(lua_State* L) {
        const char*  NAME = luaL_checkstring(L, 1);
        const double R = luaL_checknumber(L, 2), D = luaL_checknumber(L, 3), RAMP = luaL_optnumber(L, 4, 0);
        if (R > 0.02 && R < 10 && D > 0.05 && D < 10 && RAMP >= 0 && RAMP < 10)
            g_specs[NAME] = {R, D, RAMP};
        return 0;
    }
    // hl.plugin.mac_motion.shake(size, grow response, damping, ramp, shrink response, damping, ramp)
    int luaShake(lua_State* L) {
        double v[7];
        for (int i = 0; i < 7; i++)
            v[i] = luaL_checknumber(L, i + 1);
        if (v[0] >= 1 && v[0] <= 10 && v[1] > 0.02 && v[1] < 10 && v[2] > 0.05 && v[2] < 10 && v[3] >= 0 && v[3] < 10 && v[4] > 0.02 && v[4] < 10 && v[5] > 0.05 && v[5] < 10 && v[6] >= 0 && v[6] < 10)
            Cursor::g_config = {v[0], {v[1], v[2], v[3]}, {v[4], v[5], v[6]}};
        return 0;
    }
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;
    // built for another Hyprland: refuse. The shell notices and uses its own (QML) effect.
    if (std::string{__hyprland_api_get_hash()} != std::string{__hyprland_api_get_client_hash()})
        throw std::runtime_error("[mac-motion] built for another Hyprland version");

    g_alive   = true;
    g_pre     = Event::bus()->m_events.render.pre.listen([](PHLMONITOR m) {
        if (!g_withoutMomentum)
            Momentum::beforeFrame(m);
#ifdef MM_TEST
        watchFrame(m);
#endif
        onPre(m);
        Cursor::beforeFrame(m);
        if (g_tracing && Cursor::g_running)
            g_trace += std::format("{:.3f} cursor {:.5f} {:.4f}\n", std::chrono::duration<double, std::milli>(Clock::now().time_since_epoch()).count(), Cursor::g_shake.size(), Cursor::g_shake.speed());
    });
    g_move    = Event::bus()->m_events.input.mouse.move.listen([](const Vector2D&, Event::SCallbackInfo&) { Cursor::moved(Pointer::mgr()->position()); });
    g_swipe   = Event::bus()->m_events.gesture.swipe.update.listen([](IPointer::SSwipeUpdateEvent, Event::SCallbackInfo&) {
        if (const auto G = g_pUnifiedWorkspaceSwipe.get(); G && G->isGestureInProgress())
            Momentum::adopt(G->m_monitor.lock());
    });
    g_stage   = Event::bus()->m_events.render.stage.listen([](const Event::SRenderStageEvent& e) { onStage(e); });
    g_closed  = Event::bus()->m_events.window.close.listen([](PHLWINDOW w) { dropThumb(addressOf(w)); });
    g_command = HyprlandAPI::registerHyprCtlCommand(
        PHANDLE, {.name = "macmotion", .match = IPC::Socket1::COMMAND_MATCH_PREFIX, .handler = [](const IPC::Socket1::SRequest& r) -> IPC::Socket1::SResponse { return command(r.command); }});
    HyprlandAPI::addLuaFunction(PHANDLE, "mac_motion", "spec", luaSpec);
    HyprlandAPI::addLuaFunction(PHANDLE, "mac_motion", "send", luaSend);
    HyprlandAPI::addLuaFunction(PHANDLE, "mac_motion", "shake", luaShake);
    return {"mac-motion", "Interruptible genie with live windows", "mac-motion", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    g_alive = false;
    g_pre.reset();
    g_stage.reset();
    g_closed.reset();
    g_swipe.reset();
    g_move.reset();
    Cursor::forget();
    Momentum::forget();
    // nobody may stay parked without a Dock tile to come back from: the shell shows one for every
    // parked window, so letting the flights go is enough
    g_flights.clear();
    while (!g_thumbs.empty())
        dropThumb(g_thumbs.begin()->first);
    if (g_command)
        HyprlandAPI::unregisterHyprCtlCommand(PHANDLE, g_command);
    HyprlandAPI::removeLuaFunction(PHANDLE, "mac_motion", "spec");
    HyprlandAPI::removeLuaFunction(PHANDLE, "mac_motion", "send");
    HyprlandAPI::removeLuaFunction(PHANDLE, "mac_motion", "shake");
    if (g_gl.shader) {
        g_pHyprOpenGL->makeEGLCurrent();
        glDeleteBuffers(1, &g_gl.vbo);
        glDeleteVertexArrays(1, &g_gl.vao);
        g_gl.shader.reset();
    }
    if (g_stencil.rb) {
        g_pHyprOpenGL->makeEGLCurrent();
        glDeleteRenderbuffers(1, &g_stencil.rb);
        g_stencil = {};
    }
}
